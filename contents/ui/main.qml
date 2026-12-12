import QtQuick

import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root

    // ---- quota state (mirrored into representations) ----
    property real remaining: -1
    property real spent: -1
    property real limit: -1
    property string resetAt: ""
    property string scope: ""
    property string window: ""
    property real lastCost: -1
    property int lastTokens: -1
    property string fetchedAt: ""
    property bool loading: false
    property string errorText: ""
    property var samples: []
    property string pendingSource: ""

    readonly property real fraction: (limit > 0 && remaining >= 0) ? Math.min(1, Math.max(0, remaining / limit)) : -1
    readonly property string accentColor: fraction < 0 ? "#808080" : (fraction < 0.20 ? "#d64541" : (fraction < 0.50 ? "#d99a26" : "#3da35d"))
    readonly property real widestAmount: Math.max(limit > 0 ? limit : 0, remaining > 0 ? remaining : 0)

    Plasmoid.backgroundHints: PlasmaCore.Types.DefaultBackground
    toolTipMainText: remaining >= 0 ? "$" + remaining.toFixed(2) + " " + i18n("remaining today") : i18n("FreeInference quota")
    toolTipSubText: resetAt ? i18n("Daily quota resets ") + Qt.formatDateTime(new Date(resetAt), "ddd HH:mm") : i18n("Open popup for quota details")

    preferredRepresentation: compactRepresentation

    compactRepresentation: CompactRepresentation {
        remaining: root.remaining
        widestAmount: root.widestAmount
        onToggled: root.expanded = !root.expanded
    }

    fullRepresentation: FullRepresentation {
        remaining: root.remaining
        spent: root.spent
        limit: root.limit
        fraction: root.fraction
        resetAt: root.resetAt
        scope: root.scope
        window: root.window
        lastCost: root.lastCost
        lastTokens: root.lastTokens
        fetchedAt: root.fetchedAt
        loading: root.loading
        errorText: root.errorText
        samples: root.samples
        accentColor: root.accentColor
        onRefreshRequested: root.refresh()
        onKeyRequested: root.storeKey()
    }

    // Manual refresh only: Refresh button (and key import, which
    // refreshes after storing) are the only triggers. Opening the
    // popup never spends quota.

    Component.onCompleted: loadCache()

    function loadCache() {
        if (Plasmoid.configuration.lastRemaining >= 0) {
            remaining = Plasmoid.configuration.lastRemaining;
            spent = Plasmoid.configuration.lastSpent;
            limit = Plasmoid.configuration.lastLimit;
            resetAt = Plasmoid.configuration.lastResetAt;
            fetchedAt = Plasmoid.configuration.lastFetched;
            scope = Plasmoid.configuration.lastScope || "";
            window = Plasmoid.configuration.lastWindow || "";
            lastCost = Plasmoid.configuration.lastCost;
            lastTokens = Plasmoid.configuration.lastTokens;
        }
        try {
            var parsed = JSON.parse(Plasmoid.configuration.history || "[]");
            if (parsed && parsed.length) {
                samples = parsed.filter(function (s) {
                    return s && typeof s === "object" && isFinite(Number(s.r)) && Number(s.r) >= 0;
                }).map(function (s) {
                    return {
                        "t": isFinite(Number(s.t)) ? Number(s.t) : 0,
                        "r": Number(s.r),
                        "l": (isFinite(Number(s.l)) && Number(s.l) > 0) ? Number(s.l) : 0,
                        "x": (typeof s.x === "string") ? s.x : ""
                    };
                }).slice(-48);
            }
        } catch (e) {
            samples = [];
        }
    }

    function saveCache() {
        Plasmoid.configuration.lastRemaining = remaining;
        Plasmoid.configuration.lastSpent = spent;
        Plasmoid.configuration.lastLimit = limit;
        Plasmoid.configuration.lastResetAt = resetAt;
        Plasmoid.configuration.lastFetched = fetchedAt;
        Plasmoid.configuration.lastScope = scope;
        Plasmoid.configuration.lastWindow = window;
        Plasmoid.configuration.lastCost = lastCost;
        Plasmoid.configuration.lastTokens = lastTokens;
        Plasmoid.configuration.history = JSON.stringify(samples);
    }

    function helperCommand(args) {
        var scriptPath = decodeURIComponent(Qt.resolvedUrl("../code/fetch_quota.py").toString().replace("file://", ""));
        var q = String.fromCharCode(39);
        var quoted = q + scriptPath.split(q).join(q + String.fromCharCode(92) + q + q) + q;
        return "python3 " + quoted + (args ? " " + args : "");
    }

    function startHelper(cmd) {
        pendingSource = cmd;
        execSource.connectSource(cmd);
        loadTimer.restart();
    }

    function refresh() {
        if (loading) {
            return;
        }
        loading = true;
        errorText = "";
        startHelper(helperCommand(""));
    }

    function storeKey() {
        if (loading) {
            return;
        }
        loading = true;
        errorText = "";
        startHelper(helperCommand("--store-clipboard"));
    }

    function applyData(data) {
        if (data && data.action === "store") {
            if (data.ok) {
                errorText = "";
                refresh();
            } else {
                errorText = data.error ? String(data.error) : i18n("Key import failed");
            }
            return;
        }
        if (!data || !data.ok) {
            errorText = (data && data.error) ? String(data.error) : i18n("Quota fetch failed");
            return;
        }
        var newRemaining = Number(data.remaining_usd);
        var newSpent = Number(data.spent_usd);
        var newLimit = Number(data.quota_usd);
        if (!isFinite(newRemaining) || !isFinite(newSpent) || !isFinite(newLimit)
                || newRemaining < 0 || newSpent < 0 || newLimit <= 0) {
            errorText = i18n("Quota fetch failed");
            return;
        }
        remaining = newRemaining;
        spent = newSpent;
        limit = newLimit;
        resetAt = String(data.reset_at || "");
        scope = String(data.scope || "");
        window = String(data.window || "");
        lastCost = isFinite(Number(data.cost_usd)) ? Number(data.cost_usd) : -1;
        lastTokens = isFinite(Number(data.total_tokens)) ? (Number(data.total_tokens) | 0) : -1;
        fetchedAt = String(data.fetched_at || "");
        errorText = "";
        // concat, not push: reassignment notifies bindings (mutation trap).
        samples = samples.concat([{ "t": Date.now(), "r": remaining, "l": limit, "x": resetAt }]).slice(-48);
        saveCache();
    }

    Timer {
        id: loadTimer
        interval: 30000
        onTriggered: {
            if (root.loading) {
                if (root.pendingSource) {
                    execSource.disconnectSource(root.pendingSource);
                    root.pendingSource = "";
                }
                root.loading = false;
                root.errorText = i18n("Quota fetch timed out");
            }
        }
    }

    Plasma5Support.DataSource {
        id: execSource
        engine: "executable"
        connectedSources: []

        onNewData: function (sourceName, data) {
            if (sourceName === root.pendingSource) {
                root.pendingSource = "";
            }
            disconnectSource(sourceName);
            loadTimer.stop();
            root.loading = false;
            var out = (data && data["stdout"]) ? String(data["stdout"]).trim() : "";
            var parsed = null;
            try {
                parsed = out ? JSON.parse(out) : null;
            } catch (e) {
                parsed = null;
            }
            if (parsed) {
                root.applyData(parsed);
            } else {
                var code = data ? data["exit code"] : -1;
                root.errorText = i18n("Quota helper failed (exit %1)", code);
            }
        }
    }
}
