import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

// Seiten: 0 Jetzt, 1 Heute, 2 Vertretungen, 3 Info
class MainView extends WatchUi.View {

    static var page = 0;
    // Weiches Scrollen der Heute-Liste (Pixel)
    static var scrollCur = 0.0;
    static var scrollTarget = 0.0;
    static var scrollMax = 0.0;
    static var scrollInit = false;
    static var ROW_H = 42;
    // Vertretungen: Index der ersten sichtbaren Karte und Anzahl sichtbarer Karten
    static var subTop = 0;
    static var subRows = 3;
    var refresh = new Timer.Timer();
    const PAGES = 4;
    const ACCENT = 0x7986CB;
    const AMBER = 0xFFC107;
    const RED = 0xFF5252;
    const CARD = 0x1B1D2E;
    const TOP = 48;
    const BOTTOM = 34;

    function initialize() {
        View.initialize();
    }

    // Solange die Seite sichtbar ist, alle 30 s neu zeichnen (Countdown, laufende Stunde)
    function onShow() as Void {
        refresh.stop();
        refresh.start(method(:onTimer), 30000, true);
    }

    function onHide() as Void {
        refresh.stop();
    }

    function onTimer() as Void {
        WatchUi.requestUpdate();
    }

    // Vertretung/Entfall zu einem Fach (gleicher Fachname), sonst null
    function subFor(name as String) {
        var n = name.toLower();
        if (n.length() == 0) { return null; }
        for (var i = 0; i < DataStore.subs.size(); i++) {
            var f = DataStore.subs[i]["fach"].toLower();
            if (f.length() > 0 && (n.find(f) != null || f.find(n) != null)) {
                return DataStore.subs[i];
            }
        }
        return null;
    }

    function isOut(s) as Boolean {
        var art = s["art"];
        return art.find("ntfall") != null || art.find("Frei") != null;
    }

    function hm(m as Number) as String {
        return (m / 60).format("%02d") + ":" + (m % 60).format("%02d");
    }

    // Groesste Schrift, in die der Text noch hineinpasst
    function fit(dc as Dc, text as String, maxW as Number, fonts as Array<Graphics.FontType>) as Graphics.FontType {
        for (var i = 0; i < fonts.size(); i++) {
            if (dc.getTextWidthInPixels(text, fonts[i]) <= maxW) {
                return fonts[i];
            }
        }
        return fonts[fonts.size() - 1];
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        var titles = ["Jetzt", "Heute", "Vertretungen", "Info"];
        dc.setColor(ACCENT, Graphics.COLOR_TRANSPARENT);
        var title = titles[page];
        if (page == 1 && DataStore.week.length() == 1) {
            title = "Heute - " + DataStore.week + "-Woche";
        }
        dc.drawText(w / 2, 10, Graphics.FONT_SMALL, title, Graphics.TEXT_JUSTIFY_CENTER);

        var t = System.getClockTime();
        var now = t.hour * 60 + t.min;

        if (page == 0) {
            drawNow(dc, w, h, now);
        } else if (page == 1) {
            drawToday(dc, w, h, now);
        } else if (page == 2) {
            drawSubs(dc, w, h);
        } else {
            drawInfo(dc, w, h);
        }

        // Fuss: Stand links, Seitenpunkte mittig
        dc.setColor(0x777777, Graphics.COLOR_TRANSPARENT);
        if (DataStore.live && DataStore.syncMin >= 0) {
            dc.drawText(10, h - 24, Graphics.FONT_XTINY, "Stand " + hm(DataStore.syncMin), Graphics.TEXT_JUSTIFY_LEFT);
        } else {
            dc.drawText(10, h - 24, Graphics.FONT_XTINY, "Beispiel", Graphics.TEXT_JUSTIFY_LEFT);
        }
        for (var i = 0; i < PAGES; i++) {
            dc.setColor(i == page ? ACCENT : 0x444444, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(w - 54 + i * 18, h - 14, i == page ? 5 : 3);
        }
    }

    function drawNow(dc as Dc, w as Number, h as Number, now as Number) as Void {
        var cur = null;
        var next = null;
        var after = null;
        for (var i = 0; i < DataStore.lessons.size(); i++) {
            var l = DataStore.lessons[i];
            if (l["s"] <= now && now < l["e"]) { cur = l; }
            else if (l["s"] > now) {
                if (next == null) { next = l; }
                else if (after == null) { after = l; }
            }
        }
        var main = cur != null ? cur : next;
        if (main == null) {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, h / 2, Graphics.FONT_LARGE, "Schule aus", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        var y = TOP + 6;
        dc.setColor(0x999999, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, y, Graphics.FONT_XTINY, cur != null ? "JETZT" : "NAECHSTE STUNDE", Graphics.TEXT_JUSTIFY_CENTER);
        y += Graphics.getFontHeight(Graphics.FONT_XTINY) + 6;

        var nameFont = fit(dc, main["n"], w - 24, [Graphics.FONT_LARGE, Graphics.FONT_MEDIUM, Graphics.FONT_SMALL]);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, y, nameFont, main["n"], Graphics.TEXT_JUSTIFY_CENTER);
        y += Graphics.getFontHeight(nameFont) + 8;

        dc.setColor(ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, y, Graphics.FONT_SMALL, hm(main["s"]) + " - " + hm(main["e"]) + "   " + main["r"], Graphics.TEXT_JUSTIFY_CENTER);
        y += Graphics.getFontHeight(Graphics.FONT_SMALL) + 12;

        // Fortschritt bzw. Countdown
        var barX = 24;
        var barW = w - 48;
        dc.setColor(0x333333, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(barX, y, barW, 10, 5);
        var label;
        if (cur != null) {
            var total = cur["e"] - cur["s"];
            var done = now - cur["s"];
            var fw = total > 0 ? (barW * done / total) : barW;
            dc.setColor(AMBER, Graphics.COLOR_TRANSPARENT);
            if (fw > 4) { dc.fillRoundedRectangle(barX, y, fw, 10, 5); }
            label = "noch " + (cur["e"] - now) + " min";
        } else {
            label = "in " + (next["s"] - now) + " min";
        }
        y += 18;
        dc.setColor(AMBER, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, y, Graphics.FONT_SMALL, label, Graphics.TEXT_JUSTIFY_CENTER);
        y += Graphics.getFontHeight(Graphics.FONT_SMALL) + 10;

        var sub = subFor(main["n"]);
        if (sub != null) {
            var out = isOut(sub);
            var line = sub["art"];
            if (!sub["vertr"].equals("")) { line = line + " " + sub["vertr"]; }
            if (!sub["raum"].equals("")) { line = line + " " + sub["raum"]; }
            dc.setColor(out ? RED : AMBER, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, y, Graphics.FONT_XTINY, line, Graphics.TEXT_JUSTIFY_CENTER);
            y += Graphics.getFontHeight(Graphics.FONT_XTINY) + 8;
        }

        var follow = cur != null ? next : after;
        if (follow != null && y < h - BOTTOM - 20) {
            dc.setColor(0x999999, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, y, Graphics.FONT_XTINY, "Danach: " + follow["n"] + " " + hm(follow["s"]), Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    function drawToday(dc as Dc, w as Number, h as Number, now as Number) as Void {
        var rowH = 42;
        var maxRows = (h - BOTTOM - TOP) / rowH;
        var size = DataStore.lessons.size();
        if (size == 0) {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, h / 2, Graphics.FONT_MEDIUM, "Keine Stunden", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        var viewH = h - BOTTOM - TOP;
        scrollMax = (size * rowH - viewH).toFloat();
        if (scrollMax < 0) { scrollMax = 0.0; }
        // Beim Start und bei jeder neuen Handy-Nachricht (idx) zur laufenden
        // bzw. naechsten Stunde scrollen.
        if (!scrollInit || DataStore.idxFresh) {
            var start = 0;
            if (DataStore.idxFresh && DataStore.idx >= 0) {
                start = DataStore.idx;
            } else {
                for (var i = 0; i < size; i++) {
                    if (DataStore.lessons[i]["e"] > now) { start = i; break; }
                }
            }
            DataStore.idxFresh = false;
            if (start > size - 1) { start = size - 1; }
            if (start < 0) { start = 0; }
            scrollCur = (start * rowH).toFloat();
            if (scrollCur > scrollMax) { scrollCur = scrollMax; }
            scrollTarget = scrollCur;
            scrollInit = true;
        }
        if (scrollCur > scrollMax) { scrollCur = scrollMax; scrollTarget = scrollMax; }

        dc.setClip(0, TOP, w, viewH);
        for (var i = 0; i < size; i++) {
            var y = TOP + i * rowH - scrollCur.toNumber();
            if (y + rowH < TOP || y > h - BOTTOM) { continue; }
            var l = DataStore.lessons[i];
            var active = l["s"] <= now && now < l["e"];
            dc.setColor(active ? 0x283593 : CARD, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(6, y + 2, w - 12, rowH - 4, 10);
            var rs = subFor(l["n"]);
            if (rs != null) {
                dc.setColor(isOut(rs) ? RED : AMBER, Graphics.COLOR_TRANSPARENT);
                dc.fillRoundedRectangle(6, y + 2, 5, rowH - 4, 2);
            }
            var cy = y + rowH / 2;
            dc.setColor(active ? Graphics.COLOR_WHITE : 0xAAAAAA, Graphics.COLOR_TRANSPARENT);
            dc.drawText(16, cy, Graphics.FONT_XTINY, hm(l["s"]), Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.setColor(AMBER, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w - 16, cy, Graphics.FONT_XTINY, l["r"], Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
            var roomW = dc.getTextWidthInPixels(l["r"], Graphics.FONT_XTINY);
            var f = fit(dc, l["n"], w - 96 - roomW - 24, [Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY]);
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(86, cy, f, l["n"], Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        }
        dc.clearClip();
        if (scrollCur < scrollMax - 1) {
            dc.setColor(0x777777, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, h - 24, Graphics.FONT_XTINY, "v", Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    function drawInfo(dc as Dc, w as Number, h as Number) as Void {
        var y = TOP + 8;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, y, Graphics.FONT_MEDIUM, "Version " + DataStore.VERSION, Graphics.TEXT_JUSTIFY_CENTER);
        y += Graphics.getFontHeight(Graphics.FONT_MEDIUM) + 16;

        var status;
        if (DataStore.live && DataStore.syncMin >= 0) {
            dc.setColor(AMBER, Graphics.COLOR_TRANSPARENT);
            status = "Daten live, Stand " + hm(DataStore.syncMin);
        } else {
            dc.setColor(RED, Graphics.COLOR_TRANSPARENT);
            status = "Nur Beispieldaten";
        }
        var f = fit(dc, status, w - 24, [Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY]);
        dc.drawText(w / 2, y, f, status, Graphics.TEXT_JUSTIFY_CENTER);
        y += Graphics.getFontHeight(f) + 16;

        dc.setColor(0x999999, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, y, Graphics.FONT_XTINY, "Nachrichten: " + DataStore.msgCount, Graphics.TEXT_JUSTIFY_CENTER);
        y += Graphics.getFontHeight(Graphics.FONT_XTINY) + 8;
        if (!DataStore.live) {
            dc.drawText(w / 2, y, Graphics.FONT_XTINY, "Handy-App: Einstellungen", Graphics.TEXT_JUSTIFY_CENTER);
            y += Graphics.getFontHeight(Graphics.FONT_XTINY) + 2;
            dc.drawText(w / 2, y, Graphics.FONT_XTINY, "> An Garmin-Uhr senden", Graphics.TEXT_JUSTIFY_CENTER);
            y += Graphics.getFontHeight(Graphics.FONT_XTINY) + 2;
            dc.drawText(w / 2, y, Graphics.FONT_XTINY, "(App hier offen lassen)", Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    function drawSubs(dc as Dc, w as Number, h as Number) as Void {
        var size = DataStore.subs.size();
        if (size == 0) {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, h / 2, Graphics.FONT_MEDIUM, "Keine Vertretungen", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        var cardH = 70;
        var maxRows = (h - BOTTOM - TOP) / cardH;
        subRows = maxRows;
        if (subTop > size - maxRows) { subTop = size - maxRows; }
        if (subTop < 0) { subTop = 0; }
        var y = TOP;
        for (var i = subTop; i < size && i < subTop + maxRows; i++) {
            var s = DataStore.subs[i];
            dc.setColor(CARD, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(6, y + 2, w - 12, cardH - 6, 12);

            var art = s["art"];
            var gone = isOut(s);
            // farbiger Streifen links
            dc.setColor(gone ? RED : AMBER, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(6, y + 2, 6, cardH - 6, 3);

            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            var head = s["std"] + ". Std  " + s["fach"];
            var f = fit(dc, head, w - 44, [Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY]);
            dc.drawText(22, y + 8, f, head, Graphics.TEXT_JUSTIFY_LEFT);

            var y2 = y + 8 + Graphics.getFontHeight(f) + 4;
            dc.setColor(gone ? RED : AMBER, Graphics.COLOR_TRANSPARENT);
            dc.drawText(22, y2, Graphics.FONT_XTINY, art, Graphics.TEXT_JUSTIFY_LEFT);
            var x = 22 + dc.getTextWidthInPixels(art, Graphics.FONT_XTINY) + 12;
            var info = "";
            if (!s["vertr"].equals("")) { info = s["vertr"]; }
            if (!s["raum"].equals("")) { info = info + (info.equals("") ? "" : "  ") + s["raum"]; }
            dc.setColor(0xBBBBBB, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, y2, Graphics.FONT_XTINY, info, Graphics.TEXT_JUSTIFY_LEFT);
            y += cardH;
        }
        if (size > maxRows) {
            dc.setColor(0x777777, Graphics.COLOR_TRANSPARENT);
            var last = subTop + maxRows;
            if (last > size) { last = size; }
            dc.drawText(w / 2, h - 24, Graphics.FONT_XTINY, "" + (subTop + 1) + "-" + last + " von " + size, Graphics.TEXT_JUSTIFY_CENTER);
        }
    }
}

class MainDelegate extends WatchUi.BehaviorDelegate {

    var timer = new Timer.Timer();

    function initialize() {
        BehaviorDelegate.initialize();
    }

    // Schritt der weichen Scroll-Animation
    function tick() as Void {
        var d = MainView.scrollTarget - MainView.scrollCur;
        if (d < 1.0 && d > -1.0) {
            MainView.scrollCur = MainView.scrollTarget;
            timer.stop();
        } else {
            MainView.scrollCur = MainView.scrollCur + d * 0.3;
        }
        WatchUi.requestUpdate();
    }

    function scrollBy(px as Number) as Void {
        var t = MainView.scrollTarget + px;
        if (t < 0) { t = 0.0; }
        if (t > MainView.scrollMax) { t = MainView.scrollMax; }
        MainView.scrollTarget = t;
        timer.stop();
        timer.start(method(:tick), 33, true);
    }

    function onNextPage() as Boolean {
        if (MainView.page == 1 && MainView.scrollTarget < MainView.scrollMax - 1) {
            scrollBy(MainView.ROW_H * 2);
            return true;
        }
        if (MainView.page == 2 && MainView.subTop + MainView.subRows < DataStore.subs.size()) {
            MainView.subTop += 1;
            WatchUi.requestUpdate();
            return true;
        }
        MainView.page = (MainView.page + 1) % 4;
        WatchUi.requestUpdate();
        return true;
    }

    function onPreviousPage() as Boolean {
        if (MainView.page == 1 && MainView.scrollTarget > 1) {
            scrollBy(-MainView.ROW_H * 2);
            return true;
        }
        if (MainView.page == 2 && MainView.subTop > 0) {
            MainView.subTop -= 1;
            WatchUi.requestUpdate();
            return true;
        }
        MainView.page = (MainView.page + 3) % 4;
        WatchUi.requestUpdate();
        return true;
    }

    function onSelect() as Boolean {
        return onNextPage();
    }
}
