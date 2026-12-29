// Formatting helpers shared by the widgets.
pragma Singleton
import Quickshell
import QtQuick
import qs

Singleton {
    // 5400 -> "1h 30m", 300 -> "5m", 20 -> "20s"
    function duration(secs: real): string {
        const s = Math.round(secs);
        if (s < 60)
            return s + "s";
        const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60);
        return h ? h + "h" + (m ? " " + m + "m" : "") : m + "m";
    }
    // 12345678 -> "12.3M"
    function count(n: real): string {
        if (n >= 1e9) return (n / 1e9).toFixed(1) + "B";
        if (n >= 1e6) return (n / 1e6).toFixed(1) + "M";
        if (n >= 1e4) return Math.round(n / 1e3) + "k";
        if (n >= 1e3) return (n / 1e3).toFixed(1) + "k";
        return String(Math.round(n));
    }
    function time(ms: real): string {
        return Qt.formatTime(new Date(ms), Settings.clock24h ? "HH:mm" : "h:mm AP");
    }
    // a reset time: "14:20" today, "Tue 09:00" later
    function when(ms: real): string {
        if (!ms)
            return "";
        const d = new Date(ms), now = new Date();
        return d.toDateString() === now.toDateString() ? time(ms) : Qt.formatDate(d, "ddd") + " " + time(ms);
    }
    // "3 min ago", "2 h ago", "4 d ago", "5 mo ago", "1 y ago"
    function ago(iso: string): string {
        const s = (Date.now() - new Date(iso).getTime()) / 1000;
        if (s < 3600) return Math.max(1, Math.round(s / 60)) + " min ago";
        if (s < 86400) return Math.round(s / 3600) + " h ago";
        if (s < 60 * 86400) return Math.round(s / 86400) + " d ago";
        if (s < 365 * 86400) return Math.round(s / (30 * 86400)) + " mo ago";
        return Math.floor(s / (365 * 86400)) + " y ago";
    }
    function weekday(ms: real): string {
        return Qt.formatDate(new Date(ms), "ddd").slice(0, 2);
    }
}
