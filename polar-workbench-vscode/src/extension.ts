import * as vscode from "vscode";
import { execFile } from "node:child_process";
import * as fs from "node:fs/promises";
import * as path from "node:path";
import { promisify } from "node:util";

const execFileAsync = promisify(execFile);

interface WorkbenchFunction {
    id: string;
    name: string;
    kind: string;
    module?: string;
    registration?: string;
    source?: string;
    resources?: unknown;
    priority?: number;
    providers?: Record<string, string[] | Record<string, string>>;
    dependsOn?: string[];
    impact?: {
        dependsOn?: string[];
        dependents?: string[];
        sharedProviderUsers?: Array<{ functionId: string; providers: string[] }>;
    };
    features?: Array<Record<string, unknown>>;
    uiBindings?: Array<Record<string, unknown>>;
    inventoryRules?: Array<Record<string, unknown>>;
    lifecycleHooks?: string[];
}

interface WorkbenchIssue {
    severity: string;
    code: string;
    functionId?: string;
    source?: string;
    message: string;
}

interface WorkbenchIndex {
    analysisEngine: string;
    generatedAt: string;
    functions: Record<string, WorkbenchFunction>;
    providers: Record<string, { methods: Record<string, string>; aliases: string[]; resources: string[]; sources: string[]; dynamicDiscovery: boolean }>;
    features: Array<Record<string, unknown>>;
    uiBindings: Array<Record<string, unknown>>;
    inventoryRules: Array<Record<string, unknown>>;
    issues: WorkbenchIssue[];
    knownFailures?: Array<{ id: string; title: string; status: string; severity: string; functionIds?: string[]; summary?: string }>;
    evidence?: { state: string; reason: string; claims?: Array<Record<string, unknown>>; recorded?: Record<string, unknown> };
    changes?: {
        baseline?: string;
        addedFunctions?: string[];
        removedFunctions?: string[];
        changedFunctions?: Array<{ id: string; fields: string[]; source?: string }>;
        changedProviders?: string[];
        changedSourceFiles?: string[];
        functionsInChangedFiles?: string[];
        introducedIssues?: WorkbenchIssue[];
    };
}

class WorkbenchItem extends vscode.TreeItem {
    constructor(
        label: string,
        collapsibleState: vscode.TreeItemCollapsibleState,
        options: { description?: string; tooltip?: string; source?: string; contextValue?: string; icon?: string } = {},
    ) {
        super(label, collapsibleState);
        this.description = options.description;
        this.tooltip = options.tooltip ?? label;
        this.contextValue = options.contextValue;
        this.iconPath = options.icon ? new vscode.ThemeIcon(options.icon) : undefined;
        if (options.source) {
            this.command = {
                command: "polarWorkbench.openSource",
                title: "Open source declaration",
                arguments: [options.source],
            };
        }
    }
}

type TreeNode = {
    item: WorkbenchItem;
    children?: TreeNode[];
};

class PolarTreeProvider implements vscode.TreeDataProvider<TreeNode> {
    private readonly changed = new vscode.EventEmitter<TreeNode | undefined | null | void>();
    readonly onDidChangeTreeData = this.changed.event;

    constructor(private readonly roots: () => TreeNode[]) {}

    refresh(): void {
        this.changed.fire();
    }

    dispose(): void {
        this.changed.dispose();
    }

    getTreeItem(element: TreeNode): vscode.TreeItem {
        return element.item;
    }

    getChildren(element?: TreeNode): TreeNode[] {
        return element ? (element.children ?? []) : this.roots();
    }
}

let currentIndex: WorkbenchIndex | undefined;
let projectRoot: string | undefined;
let refreshTimer: NodeJS.Timeout | undefined;
let output: vscode.OutputChannel;
let diagnostics: vscode.DiagnosticCollection;

function findProjectRoot(): string | undefined {
    for (const folder of vscode.workspace.workspaceFolders ?? []) {
        const candidate = folder.uri.fsPath;
        try {
            const stat = require("node:fs").statSync(path.join(candidate, "polar_contracts.lua"));
            if (stat.isFile()) return candidate;
        } catch {
            // Keep looking when the workspace contains more than one folder.
        }
    }
    return undefined;
}

async function runWorkbench(command: string, extraArgs: string[] = []): Promise<{ code: number; stdout: string; stderr: string }> {
    if (!projectRoot) throw new Error("Open the Polar Hub project folder first.");
    const python = vscode.workspace.getConfiguration("polarWorkbench").get<string>("pythonCommand", "py");
    const script = path.join(projectRoot, "tools", "polar_workbench.py");
    try {
        const result = await execFileAsync(python, [script, command, ...extraArgs, "--root", projectRoot], {
            cwd: projectRoot,
            windowsHide: true,
            maxBuffer: 8 * 1024 * 1024,
        });
        return { code: 0, stdout: result.stdout, stderr: result.stderr };
    } catch (error) {
        const failure = error as NodeJS.ErrnoException & { code?: number | string; stdout?: string; stderr?: string };
        if (typeof failure.code === "number") {
            return { code: failure.code, stdout: failure.stdout ?? "", stderr: failure.stderr ?? "" };
        }
        throw error;
    }
}

async function runPythonTool(fileName: string, args: string[]): Promise<{ code: number; stdout: string; stderr: string }> {
    if (!projectRoot) throw new Error("Open the Polar Hub project folder first.");
    const python = vscode.workspace.getConfiguration("polarWorkbench").get<string>("pythonCommand", "py");
    const script = path.join(projectRoot, "tools", fileName);
    try {
        const result = await execFileAsync(python, [script, ...args, "--root", projectRoot], {
            cwd: projectRoot,
            windowsHide: true,
            maxBuffer: 8 * 1024 * 1024,
        });
        return { code: 0, stdout: result.stdout, stderr: result.stderr };
    } catch (error) {
        const failure = error as NodeJS.ErrnoException & { code?: number | string; stdout?: string; stderr?: string };
        if (typeof failure.code === "number") {
            return { code: failure.code, stdout: failure.stdout ?? "", stderr: failure.stderr ?? "" };
        }
        throw error;
    }
}

async function refreshEvidence(): Promise<void> {
    if (!projectRoot || !currentIndex) return;
    const result = await runPythonTool("polar_evidence.py", ["check"]);
    output.appendLine(result.stdout.trim());
    if (result.stderr.trim()) output.appendLine(result.stderr.trim());
    const reportPath = path.join(projectRoot, ".polar-workbench", "real-evidence-report.json");
    try {
        currentIndex.evidence = JSON.parse(await fs.readFile(reportPath, "utf8"));
    } catch {
        currentIndex.evidence = undefined;
    }
}

async function readIndex(): Promise<WorkbenchIndex> {
    if (!projectRoot) throw new Error("Polar Hub project folder not found.");
    const file = path.join(projectRoot, ".polar-workbench", "function-index.json");
    return JSON.parse(await fs.readFile(file, "utf8")) as WorkbenchIndex;
}

function parseSource(source?: string): { uri: vscode.Uri; line: number } | undefined {
    if (!source || !projectRoot) return undefined;
    const split = source.lastIndexOf(":");
    if (split < 0) return undefined;
    const relative = source.slice(0, split);
    const parsedLine = Number(source.slice(split + 1));
    if (!Number.isFinite(parsedLine)) return undefined;
    return { uri: vscode.Uri.file(path.join(projectRoot, relative)), line: Math.max(0, parsedLine - 1) };
}

async function openSource(source?: string): Promise<void> {
    const target = parseSource(source);
    if (!target) return;
    const document = await vscode.workspace.openTextDocument(target.uri);
    const editor = await vscode.window.showTextDocument(document, vscode.ViewColumn.One);
    const position = new vscode.Position(Math.min(target.line, Math.max(0, document.lineCount - 1)), 0);
    editor.selection = new vscode.Selection(position, position);
    editor.revealRange(new vscode.Range(position, position), vscode.TextEditorRevealType.InCenter);
}

function resourceText(resources: unknown): string {
    if (Array.isArray(resources)) return resources.join(", ") || "none";
    if (resources && typeof resources === "object") {
        const object = resources as Record<string, unknown>;
        if (object.dynamic) return `dynamic: ${String(object.dynamic)}`;
        return Object.entries(object).filter(([, value]) => value === true).map(([key]) => key).join(", ") || "none";
    }
    return "none";
}

function methodNames(raw: string[] | Record<string, string> | undefined): string[] {
    if (Array.isArray(raw)) return raw;
    return raw ? Object.keys(raw) : [];
}

function sourceItem(label: string, description: string, source?: string, icon = "symbol-field"): TreeNode {
    return { item: new WorkbenchItem(label, vscode.TreeItemCollapsibleState.None, { description, source, icon }) };
}

function functionNode(fn: WorkbenchFunction): TreeNode {
    const children: TreeNode[] = [
        sourceItem("Kind", fn.kind || "unknown"),
        sourceItem("Module", fn.module || "not declared"),
        sourceItem("Forge resources", resourceText(fn.resources)),
        sourceItem("Priority", String(fn.priority ?? "dynamic / unspecified")),
    ];
    const providerNodes = Object.entries(fn.providers ?? {}).map(([provider, methods]) =>
        sourceItem(provider, methodNames(methods).join(", ") || "methods not enumerated", fn.source, "symbol-interface"));
    if (providerNodes.length) children.push({
        item: new WorkbenchItem("Providers", vscode.TreeItemCollapsibleState.Expanded, { icon: "extensions" }),
        children: providerNodes,
    });
    const featureNodes = (fn.features ?? []).map(feature => sourceItem(
        String(feature.name ?? feature.id ?? "Feature"),
        String(feature.contractId ? `contract ${feature.contractId}` : feature.id ?? ""),
        String(feature.source ?? fn.source ?? ""),
        "symbol-event",
    ));
    if (featureNodes.length) children.push({
        item: new WorkbenchItem("Features", vscode.TreeItemCollapsibleState.Expanded, { icon: "symbol-enum" }),
        children: featureNodes,
    });
    const ruleNodes = (fn.inventoryRules ?? []).map(rule => sourceItem(
        String(rule.item ?? "Inventory rule"),
        `${String(rule.maximumMethod ?? "max")} · ${String(rule.scope ?? "default")} · option ${String(rule.optionKey ?? "unknown")}`,
        String(rule.definitionSource ?? rule.source ?? fn.source ?? ""),
        "archive",
    ));
    if (ruleNodes.length) children.push({
        item: new WorkbenchItem("Inventory rules", vscode.TreeItemCollapsibleState.Expanded, { icon: "package" }),
        children: ruleNodes,
    });
    const uiNodes = (fn.uiBindings ?? []).map(binding => sourceItem(
        String(binding.controlId ?? "UI control"),
        `${String(binding.mode ?? "mode ?")} · ${String(binding.control ?? "")}`,
        String(binding.source ?? fn.source ?? ""),
        "layout",
    ));
    if (uiNodes.length) children.push({
        item: new WorkbenchItem("UI bindings", vscode.TreeItemCollapsibleState.Collapsed, { icon: "symbol-color" }),
        children: uiNodes,
    });
    const impact = fn.impact;
    if (impact) {
        const impactNodes: TreeNode[] = [];
        for (const dependency of impact.dependsOn ?? []) impactNodes.push(sourceItem("Depends on", dependency, fn.source, "references"));
        for (const dependent of impact.dependents ?? []) impactNodes.push(sourceItem("Required by", dependent, fn.source, "references"));
        for (const user of impact.sharedProviderUsers ?? []) {
            impactNodes.push(sourceItem(user.functionId, `shares ${user.providers.join(", ")}`, fn.source, "references"));
        }
        if (impactNodes.length) children.push({
            item: new WorkbenchItem("Impact", vscode.TreeItemCollapsibleState.Collapsed, { icon: "graph" }),
            children: impactNodes,
        });
    }
    const item = new WorkbenchItem(fn.id, vscode.TreeItemCollapsibleState.Collapsed, {
        description: `${fn.name} · ${fn.kind}`,
        tooltip: `${fn.name}\n${fn.kind}\n${fn.source ?? ""}`,
        source: fn.source,
        contextValue: "polarFunction",
        icon: "symbol-function",
    });
    return { item, children };
}

function functionRoots(): TreeNode[] {
    return Object.values(currentIndex?.functions ?? {}).sort((a, b) => a.id.localeCompare(b.id)).map(functionNode);
}

function providerRoots(): TreeNode[] {
    return Object.entries(currentIndex?.providers ?? {}).sort(([a], [b]) => a.localeCompare(b)).map(([id, provider]) => {
        const children = Object.entries(provider.methods).sort(([a], [b]) => a.localeCompare(b)).map(([name, style]) =>
            sourceItem(name, style, provider.sources[0], "symbol-method"));
        for (const alias of provider.aliases ?? []) children.push(sourceItem("Alias", alias, provider.sources[0], "link"));
        for (const resource of provider.resources ?? []) children.push(sourceItem("Resource lease", resource, provider.sources[0], "lock"));
        const item = new WorkbenchItem(id, vscode.TreeItemCollapsibleState.Collapsed, {
            description: `${Object.keys(provider.methods).length} methods${provider.dynamicDiscovery ? " · runtime discovery" : ""}`,
            tooltip: `Provider ${id}\n${provider.sources.join("\n")}`,
            source: provider.sources[0],
            icon: "extensions",
        });
        return { item, children };
    });
}

function findingRoots(): TreeNode[] {
    const index = currentIndex;
    if (!index) return [];
    const changeNodes: TreeNode[] = [];
    const changes = index.changes;
    if (changes) {
        for (const id of changes.addedFunctions ?? []) changeNodes.push(sourceItem("Added function", id, index.functions[id]?.source, "diff-added"));
        for (const id of changes.removedFunctions ?? []) changeNodes.push(sourceItem("Removed function", id, undefined, "diff-removed"));
        for (const changed of changes.changedFunctions ?? []) {
            changeNodes.push(sourceItem(changed.id, changed.fields.join(", "), changed.source, "diff-modified"));
        }
        for (const file of changes.changedSourceFiles ?? []) {
            changeNodes.push(sourceItem("Changed source", file, `${file}:1`, "diff-modified"));
        }
    }
    const roots: TreeNode[] = [];
    if (index.evidence) {
        roots.push({ item: new WorkbenchItem(`Real evidence: ${index.evidence.state}`, vscode.TreeItemCollapsibleState.None, {
            description: index.evidence.reason,
            tooltip: index.evidence.reason,
            icon: index.evidence.state === "same-version" ? "verified" : "warning",
        }) });
    }
    if (changeNodes.length) roots.push({
        item: new WorkbenchItem("Change impact", vscode.TreeItemCollapsibleState.Expanded, { icon: "git-compare" }),
        children: changeNodes,
    });
    for (const issue of index.issues ?? []) {
        const severity = issue.severity === "error" ? vscode.DiagnosticSeverity.Error : vscode.DiagnosticSeverity.Warning;
        const node = new WorkbenchItem(issue.message, vscode.TreeItemCollapsibleState.None, {
            description: `${issue.code} · ${issue.functionId ?? "project"}`,
            tooltip: issue.message,
            source: issue.source,
            icon: severity === vscode.DiagnosticSeverity.Error ? "error" : "warning",
        });
        roots.push({ item: node });
    }
    const failureNodes = (index.knownFailures ?? []).map(failure => ({
        item: new WorkbenchItem(failure.title, vscode.TreeItemCollapsibleState.None, {
            description: `${failure.status} · ${failure.id}`,
            tooltip: `${failure.summary ?? failure.title}\nFunctions: ${(failure.functionIds ?? []).join(", ")}`,
            icon: failure.status === "verified-live" ? "pass" : "warning",
        }),
    }));
    if (failureNodes.length) roots.push({
        item: new WorkbenchItem("Known failures and regression status", vscode.TreeItemCollapsibleState.Collapsed, { icon: "bug" }),
        children: failureNodes,
    });
    if (!roots.length) roots.push({ item: new WorkbenchItem("No definite link issues", vscode.TreeItemCollapsibleState.None, { icon: "check" }) });
    return roots;
}

function escapeHtml(input: unknown): string {
    return String(input ?? "").replace(/[&<>"']/g, char => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", "\"": "&quot;", "'": "&#39;" })[char] ?? char);
}

async function showImpact(fn: WorkbenchFunction): Promise<void> {
    const index = currentIndex;
    if (!index) return;
    const result = await runWorkbench("impact", [fn.id, "--depth", "5", "--max-code-lines", "30000"]);
    if (result.stderr.trim()) output.appendLine(result.stderr.trim());
    let report: Record<string, any>;
    try {
        report = JSON.parse(result.stdout) as Record<string, any>;
    } catch (error) {
        output.appendLine("Impact report could not be parsed: " + String(error));
        vscode.window.showErrorMessage("Polar Workbench could not build the source-linked impact report.");
        return;
    }
    const panel = vscode.window.createWebviewPanel("polarFunctionImpact", `Polar: ${fn.id}`, vscode.ViewColumn.Beside, {
        enableScripts: false,
        localResourceRoots: [],
    });
    const metrics = Object.entries(report.summary ?? {}).map(([key, value]) =>
        '<span class="pill">' + escapeHtml(key) + ': ' + escapeHtml(value) + '</span>').join("");
    const nodeRows = (report.nodes ?? []).map((node: Record<string, unknown>) =>
        '<tr><td>' + escapeHtml(node.kind) + '</td><td><code>' + escapeHtml(node.label) + '</code></td><td>' + escapeHtml(node.source ?? "") + '</td></tr>').join("");
    const edgeRows = (report.edges ?? []).map((edge: Record<string, unknown>) =>
        '<tr><td>' + escapeHtml(edge.relation) + '</td><td><code>' + escapeHtml(edge.source) + '</code> → <code>' + escapeHtml(edge.target) + '</code></td><td>' + escapeHtml(edge.certainty) + '</td><td>' + escapeHtml(edge.evidence ?? "") + '</td></tr>').join("");
    const unresolvedRows = (report.unresolved ?? []).map((item: Record<string, unknown>) =>
        '<li><b>' + escapeHtml(item.kind) + '</b> · ' + escapeHtml(item.source ?? item.functionId ?? "") + ' · <code>' + escapeHtml(item.expression ?? item.target ?? item.reason ?? "") + '</code></li>').join("");
    const codeRows = (report.code ?? []).map((slice: Record<string, any>) =>
        '<section><h3>' + escapeHtml(slice.source) + ':' + escapeHtml(slice.startLine) + '-' + escapeHtml(slice.endLine) + '</h3><p class="meta">' + escapeHtml((slice.labels ?? []).join(", ")) + (slice.complete === false ? ' · truncated' : '') + '</p><pre><code>' + escapeHtml(slice.text) + '</code></pre></section>').join("");
    const omittedRows = (report.omittedCode ?? []).map((item: Record<string, unknown>) =>
        '<li>' + escapeHtml(item.source) + ':' + escapeHtml(item.startLine) + '-' + escapeHtml(item.endLine) + ' — ' + escapeHtml(item.reason) + '</li>').join("");
    const limitations = (report.limitations ?? []).map((item: unknown) => '<li>' + escapeHtml(item) + '</li>').join("");
    panel.webview.html = '<!doctype html><html><head><meta charset="utf-8"><style>' +
        'body{font-family:var(--vscode-font-family);color:var(--vscode-foreground);background:var(--vscode-editor-background);padding:22px;line-height:1.5}' +
        'h1{font-size:22px;margin-bottom:4px}h2{font-size:15px;color:var(--vscode-textLink-foreground);margin-top:24px}' +
        'code{color:var(--vscode-textPreformat-foreground)}.meta{opacity:.75}section{border-top:1px solid var(--vscode-panel-border);padding-top:4px}' +
        'ul{padding-left:22px}li{margin:4px 0}.pill{display:inline-block;border:1px solid var(--vscode-panel-border);border-radius:12px;padding:2px 8px;margin:4px}' +
        'table{border-collapse:collapse;width:100%;font-size:12px}td,th{border:1px solid var(--vscode-panel-border);padding:5px;vertical-align:top;text-align:left}' +
        'pre{overflow:auto;padding:12px;background:var(--vscode-textCodeBlock-background);border:1px solid var(--vscode-panel-border);white-space:pre}' +
        '</style></head><body><h1>' + escapeHtml(fn.name) + '</h1><div class="meta"><code>' + escapeHtml(fn.id) + '</code> · ' +
        escapeHtml(fn.kind) + ' · ' + escapeHtml(fn.module ?? "module not declared") + '</div><p class="meta">' +
        escapeHtml(report.engine ?? "AST impact graph") + '</p><div>' + metrics + '</div>' +
        '<section><h2>Affected graph nodes</h2><table><thead><tr><th>Kind</th><th>Node</th><th>Source</th></tr></thead><tbody>' +
        (nodeRows || '<tr><td colspan="3">No nodes resolved.</td></tr>') + '</tbody></table></section>' +
        '<section><h2>Relationship evidence</h2><table><thead><tr><th>Relation</th><th>Path</th><th>Certainty</th><th>Evidence</th></tr></thead><tbody>' +
        (edgeRows || '<tr><td colspan="4">No edges resolved.</td></tr>') + '</tbody></table></section>' +
        '<section><h2>Exact source code</h2>' + (codeRows || '<p>No source slice was available.</p>') + '</section>' +
        '<section><h2>Unresolved / dynamic links</h2><ul>' + (unresolvedRows || '<li>No unresolved links in this impact radius.</li>') + '</ul></section>' +
        '<section><h2>Omitted source code</h2><ul>' + (omittedRows || '<li>No source ranges were omitted.</li>') + '</ul></section>' +
        '<section><h2>Analysis limits</h2><ul>' + limitations + '</ul></section>' +
        '<p class="meta">Code slices are copied from indexed source files; every relation carries its source and certainty.</p></body></html>';
}

async function loadAndRefresh(context: vscode.ExtensionContext, notify = false): Promise<void> {
    if (!projectRoot) return;
    try {
        const result = await runWorkbench("scan");
        output.appendLine(result.stdout.trim());
        if (result.stderr.trim()) output.appendLine(result.stderr.trim());
        currentIndex = await readIndex();
        for (const provider of context.subscriptions.filter(value => value instanceof PolarTreeProvider) as PolarTreeProvider[]) {
            provider.refresh();
        }
        updateDiagnostics(currentIndex);
        if (notify && currentIndex.issues.length) {
            vscode.window.showWarningMessage(`Polar Workbench found ${currentIndex.issues.length} static link issue(s).`);
        }
    } catch (error) {
        output.appendLine(`Polar Workbench error: ${String(error)}`);
        if (notify) vscode.window.showErrorMessage(`Polar Workbench could not scan: ${String(error)}`);
    }
}

function updateDiagnostics(index: WorkbenchIndex): void {
    diagnostics.clear();
    const grouped = new Map<string, vscode.Diagnostic[]>();
    for (const issue of index.issues ?? []) {
        const source = parseSource(issue.source ?? (issue.functionId ? index.functions[issue.functionId]?.source : undefined));
        if (!source) continue;
        const diagnostic = new vscode.Diagnostic(
            new vscode.Range(source.line, 0, source.line, 1),
            `[${issue.code}] ${issue.message}`,
            issue.severity === "error" ? vscode.DiagnosticSeverity.Error : vscode.DiagnosticSeverity.Warning,
        );
        diagnostic.source = "Polar Function Workbench";
        diagnostic.code = issue.code;
        const key = source.uri.toString();
        grouped.set(key, [...(grouped.get(key) ?? []), diagnostic]);
        diagnostics.set(source.uri, grouped.get(key)!);
    }
}

export async function activate(context: vscode.ExtensionContext): Promise<void> {
    projectRoot = findProjectRoot();
    output = vscode.window.createOutputChannel("Polar Function Workbench");
    diagnostics = vscode.languages.createDiagnosticCollection("polar-workbench");
    context.subscriptions.push(output, diagnostics);
    if (!projectRoot) {
        output.appendLine("Open a workspace containing polar_contracts.lua to activate Polar Workbench.");
        return;
    }

    const functions = new PolarTreeProvider(functionRoots);
    const providers = new PolarTreeProvider(providerRoots);
    const findings = new PolarTreeProvider(findingRoots);
    context.subscriptions.push(functions, providers, findings);
    context.subscriptions.push(vscode.window.registerTreeDataProvider("polarWorkbench.functions", functions));
    context.subscriptions.push(vscode.window.registerTreeDataProvider("polarWorkbench.providers", providers));
    context.subscriptions.push(vscode.window.registerTreeDataProvider("polarWorkbench.findings", findings));

    const refresh = async (notify = false) => {
        const result = await runWorkbench("scan");
        output.appendLine(result.stdout.trim());
        if (result.stderr.trim()) output.appendLine(result.stderr.trim());
        currentIndex = await readIndex();
        await refreshEvidence();
        functions.refresh(); providers.refresh(); findings.refresh();
        updateDiagnostics(currentIndex);
        if (notify) vscode.window.showInformationMessage(`Polar Workbench: ${Object.keys(currentIndex.functions).length} functions indexed.`);
    };

    context.subscriptions.push(vscode.commands.registerCommand("polarWorkbench.refresh", async () => {
        await vscode.window.withProgress({ location: vscode.ProgressLocation.Notification, title: "Refreshing Polar function map" }, () => refresh(true));
    }));
    context.subscriptions.push(vscode.commands.registerCommand("polarWorkbench.openCatalog", async () => {
        await refresh();
        const file = vscode.Uri.file(path.join(projectRoot!, ".polar-workbench", "function-index.md"));
        const document = await vscode.workspace.openTextDocument(file);
        await vscode.window.showTextDocument(document, vscode.ViewColumn.Active);
    }));
    context.subscriptions.push(vscode.commands.registerCommand("polarWorkbench.inspectFunction", async (item?: TreeNode) => {
        await refresh();
        const entries = Object.values(currentIndex?.functions ?? {});
        const picked = item?.item.contextValue === "polarFunction"
            ? entries.find(fn => String(item.item.label) === fn.id)
            : await vscode.window.showQuickPick(entries.map(fn => ({ label: fn.id, description: `${fn.name} · ${fn.kind}`, fn })), { placeHolder: "Choose a Polar function" }).then(value => value?.fn);
        if (picked) await showImpact(picked);
    }));
    context.subscriptions.push(vscode.commands.registerCommand("polarWorkbench.check", async () => {
        const result = await runWorkbench("check");
        output.appendLine(result.stdout.trim());
        if (result.stderr.trim()) output.appendLine(result.stderr.trim());
        currentIndex = await readIndex();
        functions.refresh(); providers.refresh(); findings.refresh();
        updateDiagnostics(currentIndex);
        if (result.code === 0) vscode.window.showInformationMessage("Polar Workbench: no definite static link issues found.");
        else vscode.window.showWarningMessage("Polar Workbench reported issues. See the Problems panel and Changes & Findings.");
    }));
    context.subscriptions.push(vscode.commands.registerCommand("polarWorkbench.simulate", async (item?: TreeNode) => {
        await refresh();
        const entries = Object.values(currentIndex?.functions ?? {});
        const picked = item?.item.contextValue === "polarFunction"
            ? entries.find(fn => String(item.item.label) === fn.id)
            : await vscode.window.showQuickPick(entries.map(fn => ({ label: fn.id, description: `${fn.name} · ${fn.kind}`, fn })), { placeHolder: "Choose a function contract to simulate" }).then(value => value?.fn);
        if (!picked) return;
        const scenario = await vscode.window.showQuickPick([
            { label: "all", description: "Run every mock scenario" },
            { label: "inventory-cap", description: "Inventory limit and one-time disable notification" },
            { label: "cooldown-block", description: "Cooldown contract disables a blocked task" },
            { label: "stale-context", description: "Old generation cannot commit effects" },
            { label: "provider-failure", description: "Failed Provider call cannot report success" },
            { label: "exclusive-resource", description: "Second task waits for resource release" },
        ], { placeHolder: "Choose a mock scenario" });
        if (!scenario) return;
        const result = await runPythonTool("polar_simulator.py", [picked.id, scenario.label]);
        output.appendLine(result.stdout.trim());
        if (result.stderr.trim()) output.appendLine(result.stderr.trim());
        await vscode.window.showTextDocument(await vscode.workspace.openTextDocument({ content: result.stdout, language: "json" }), vscode.ViewColumn.Beside);
    }));
    context.subscriptions.push(vscode.commands.registerCommand("polarWorkbench.checkEvidence", async () => {
        const result = await runPythonTool("polar_evidence.py", ["check"]);
        output.appendLine(result.stdout.trim());
        if (result.stderr.trim()) output.appendLine(result.stderr.trim());
        currentIndex = await readIndex();
        await refreshEvidence();
        findings.refresh();
        vscode.window.showInformationMessage(result.stdout.split(/\r?\n/)[0] ?? "Real evidence checked.");
    }));
    context.subscriptions.push(vscode.commands.registerCommand("polarWorkbench.importRealSnapshot", async () => {
        const selected = await vscode.window.showOpenDialog({ canSelectMany: false, filters: { "JSON snapshot": ["json"] }, openLabel: "Import Real snapshot" });
        if (!selected?.[0]) return;
        const result = await runPythonTool("polar_evidence.py", ["import-current", selected[0].fsPath]);
        output.appendLine(result.stdout.trim());
        if (result.stderr.trim()) output.appendLine(result.stderr.trim());
        await runPythonTool("polar_evidence.py", ["check"]);
        currentIndex = await readIndex();
        await refreshEvidence();
        findings.refresh();
    }));
    context.subscriptions.push(vscode.commands.registerCommand("polarWorkbench.openSource", (source?: string) => openSource(source)));

    const refreshOnSave = vscode.workspace.getConfiguration("polarWorkbench").get<boolean>("refreshOnSave", true);
    if (refreshOnSave) {
        const watcher = vscode.workspace.createFileSystemWatcher("**/*.{lua,luau}");
        const schedule = () => {
            if (refreshTimer) clearTimeout(refreshTimer);
            refreshTimer = setTimeout(() => void refresh(), 350);
        };
        context.subscriptions.push(watcher, watcher.onDidChange(schedule), watcher.onDidCreate(schedule), watcher.onDidDelete(schedule));
    }
    await refresh();
}

export function deactivate(): void {
    if (refreshTimer) clearTimeout(refreshTimer);
}
