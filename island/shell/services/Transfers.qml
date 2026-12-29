// Files sent here from a phone or another computer with LocalSend. islandd
// does the receiving (daemon/integrations/localsend.py); this shows requests
// in the pill (OfferView), progress (TransferView), and what arrived.
pragma Singleton
import Quickshell
import QtQuick
import qs

Singleton {
    id: root

    readonly property var state: Daemon.localsend
    readonly property string status: state.status || "off"   // off, ready, app, error
    // { id, sender, device, count, size, names, kinds }, or null
    readonly property var offer: state.offer ?? null
    readonly property var transfer: state.transfer ?? null   // the same plus received, done
    // kept while the pill fades out
    property var lastOffer: null
    property var lastTransfer: null
    readonly property real progress: !transfer ? -1 : transfer.size > 0 ? transfer.received / transfer.size : 1
    signal offered()

    property string _seen: ""
    onOfferChanged: {
        if (!offer)
            return;
        lastOffer = offer;
        if (offer.id !== _seen) {
            _seen = offer.id;
            offered();
        }
    }
    onTransferChanged: if (transfer) lastTransfer = transfer

    function accept(): string { return _answer("accept", offer); }
    function decline(): string { return _answer("decline", offer); }
    function cancel(): string { return _answer("cancel", transfer); }
    function _answer(what: string, which: var): string {
        if (!which)
            return what === "cancel" ? "nothing is being received" : "nothing to " + what;
        Daemon.send({ cmd: "localsend." + what, id: which.id });
        return "ok";
    }

    // ---- wording
    function size(b: real): string {
        if (b < 1000) return b + " B";
        if (b < 1e6) return Math.round(b / 1e3) + " KB";
        if (b < 1e9) return (b / 1e6).toFixed(b < 1e7 ? 1 : 0) + " MB";
        return (b / 1e9).toFixed(1) + " GB";
    }
    // "3 photos", "2 photos, 1 video"
    function what(kinds: var, count: int): string {
        const words = { image: ["photo", "photos"], video: ["video", "videos"], audio: ["audio file", "audio files"], file: ["file", "files"] };
        const parts = Object.keys(words).filter(k => kinds && kinds[k]).map(k => kinds[k] + " " + words[k][kinds[k] === 1 ? 0 : 1]);
        return parts.length && parts.length <= 2 ? parts.join(", ") : count + (count === 1 ? " file" : " files");
    }
    function baseName(path: string): string {
        return String(path || "").split("/").pop();
    }
    function deviceIcon(kind: string): int {
        return kind === "mobile" ? 0xf3cd : kind === "web" ? 0xf0ac : kind === "server" || kind === "headless" ? 0xf233 : 0xf109;
    }

    // ---- what arrived: through Notifs, so it's in the bell's history too
    function _open(e: var): void {
        const file = e.saved === 1 && e.paths.length ? e.paths[0] : "";
        Quickshell.execDetached(["xdg-open", file || e.folder]);
    }
    // accepted files, once they are all here
    function _copy(e: var): bool {
        if (!Settings.receiveCopy || !e.paths.length || e.paths.length !== e.saved)
            return false;
        Quickshell.execDetached(["python3", "-I", Quickshell.shellPath("services/clip.py"), ...e.paths]);
        return true;
    }
    Connections {
        target: Daemon
        function onReceived(e) {
            if (e.kind === "text") {
                const link = /^https?:\/\/\S+$/i.test(e.text.trim());
                // texts come without a request, so this copies whatever anyone on the network sends
                const copy = () => Quickshell.execDetached(["wl-copy", "--", link ? e.text.trim() : e.text]);
                if (Settings.receiveCopy)
                    copy();
                Notifs.post({
                    app: e.sender, glyph: link ? 0xf0c1 : 0xf27a, important: true,
                    summary: e.text.trim().slice(0, 300), body: Settings.receiveCopy ? (link ? "Link copied" : "Copied") : link ? "Click to copy the link" : "Click to copy",
                    run: copy
                });
            } else if (e.kind === "done") {
                const copied = root._copy(e);
                const picture = e.saved === 1 && e.kinds.image && /\.(jpe?g|png|webp|gif|bmp)$/i.test(e.paths[0]);
                Notifs.post({
                    app: e.sender, important: true,
                    glyph: picture ? 0 : 0xf00c, image: picture ? "file://" + e.paths[0].split("/").map(encodeURIComponent).join("/") : "",
                    summary: e.saved === 1 ? root.baseName(e.paths[0]) : "Received " + root.what(e.kinds, e.count),
                    body: (e.saved === 1 ? (copied ? "Copied" : "Received") + " · click to open" : (copied ? "Copied" : root.size(e.size)) + " · click to open the folder"),
                    run: () => root._open(e)
                });
            } else {
                Notifs.post({
                    app: e.sender, glyph: 0xf071, accent: Theme.danger, important: true,
                    summary: e.saved ? "Only " + e.saved + " of " + e.count + " files arrived" : "Nothing was received",
                    body: e.error || "",
                    run: () => { if (e.saved) root._open(e); }
                });
            }
        }
        function onConnectedChanged() { root._config(); }
    }

    // ---- islandd receives only while a shell asks it to
    function _config(): void {
        if (Daemon.connected)
            Daemon.send({ cmd: "localsend.config", on: Settings.receive, name: Settings.receiveName, folder: Settings.receiveFolder });
    }
    Connections {
        target: Settings
        function onReceiveChanged() { root._config(); }
        function onReceiveNameChanged() { root._config(); }
        function onReceiveFolderChanged() { root._config(); }
    }
    Component.onCompleted: _config()
}
