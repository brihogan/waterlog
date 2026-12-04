import Toybox.Graphics;
import Toybox.Lang;

// An up (^) or down (v) chevron centered at (cx, cy).
function drawChevron(dc as Dc, cx as Number, cy as Number, up as Boolean) as Void {
    dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
    dc.setPenWidth(3);
    if (up) {
        dc.drawLine(cx - 10, cy + 7, cx, cy);
        dc.drawLine(cx, cy, cx + 10, cy + 7);
    } else {
        dc.drawLine(cx - 10, cy - 7, cx, cy);
        dc.drawLine(cx, cy, cx + 10, cy - 7);
    }
    dc.setPenWidth(1);
}

// Draws a small white icon centered at (cx, cy), sized to sit inside the
// Instinct's round upper-right sub-display (~r24). 1-bpp friendly: simple
// fills, polygons, arcs and lines only.
function drawMenuIcon(dc as Dc, sym as Symbol, cx as Number, cy as Number) as Void {
    dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);

    if (sym == :drop) {
        // Pee-pee: a teardrop pointing up.
        dc.fillPolygon([[cx, cy - 14], [cx - 9, cy + 2], [cx + 9, cy + 2]]);
        dc.fillCircle(cx, cy + 3, 9);

    } else if (sym == :cup) {
        // Drink: a glass (trapezoid, wider at top) with a rim line.
        dc.fillPolygon([[cx - 10, cy - 11], [cx + 10, cy - 11], [cx + 6, cy + 12], [cx - 6, cy + 12]]);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawLine(cx - 8, cy - 4, cx + 8, cy - 4);   // "water" line
        dc.setPenWidth(1);

    } else if (sym == :flag) {
        // Event: a pennant flag on a pole.
        dc.setPenWidth(2);
        dc.drawLine(cx - 7, cy - 13, cx - 7, cy + 13);   // pole
        dc.setPenWidth(1);
        dc.fillPolygon([[cx - 7, cy - 13], [cx + 11, cy - 8], [cx - 7, cy - 2]]); // pennant

    } else if (sym == :face) {
        // Mood: a simple smiley — round face, two eyes, a smile arc.
        dc.setPenWidth(2);
        dc.drawCircle(cx, cy, 13);
        dc.setPenWidth(1);
        dc.fillCircle(cx - 5, cy - 4, 2);                // left eye
        dc.fillCircle(cx + 5, cy - 4, 2);                // right eye
        dc.setPenWidth(2);
        dc.drawArc(cx, cy + 1, 7, Graphics.ARC_COUNTER_CLOCKWISE, 200, 340);  // smile
        dc.setPenWidth(1);

    } else if (sym == :undo) {
        // Undo: a back-arrow — top bar, a hook curving down on the right, and
        // an arrowhead pointing left.
        dc.setPenWidth(3);
        dc.drawLine(cx - 3, cy - 7, cx + 7, cy - 7);                  // top bar
        dc.drawArc(cx + 7, cy, 7, Graphics.ARC_CLOCKWISE, 90, 340);  // right-side hook
        dc.setPenWidth(1);
        dc.fillPolygon([[cx - 11, cy - 7], [cx - 1, cy - 13], [cx - 1, cy - 1]]); // arrowhead

    } else if (sym == :clock) {
        // History: a clock face with two hands.
        dc.setPenWidth(2);
        dc.drawCircle(cx, cy, 12);
        dc.drawLine(cx, cy, cx, cy - 8);
        dc.drawLine(cx, cy, cx + 6, cy + 2);
        dc.setPenWidth(1);

    } else if (sym == :sync) {
        // Sync: up + down arrows (transfer).
        dc.setPenWidth(2);
        dc.drawLine(cx - 6, cy - 8, cx - 6, cy + 10);
        dc.fillPolygon([[cx - 6, cy - 13], [cx - 11, cy - 5], [cx - 1, cy - 5]]);
        dc.drawLine(cx + 6, cy - 10, cx + 6, cy + 8);
        dc.fillPolygon([[cx + 6, cy + 13], [cx + 1, cy + 5], [cx + 11, cy + 5]]);
        dc.setPenWidth(1);

    } else if (sym == :trash) {
        // Clear all: a trash can.
        dc.fillRectangle(cx - 10, cy - 9, 20, 3);     // lid
        dc.fillRectangle(cx - 3, cy - 13, 6, 3);       // handle
        dc.setPenWidth(2);
        dc.drawRectangle(cx - 7, cy - 4, 14, 16);      // body
        dc.drawLine(cx - 2, cy, cx - 2, cy + 9);
        dc.drawLine(cx + 3, cy, cx + 3, cy + 9);
        dc.setPenWidth(1);

    } else if (sym == :gear) {
        // Settings: three sliders (tracks with offset knobs).
        dc.setPenWidth(2);
        for (var i = 0; i < 3; i += 1) {
            var yy = cy - 9 + i * 9;
            dc.drawLine(cx - 11, yy, cx + 11, yy);
            dc.fillCircle(cx - 6 + i * 7, yy, 3);
        }
        dc.setPenWidth(1);

    } else if (sym == :bang) {
        // Urgency: a bold exclamation mark.
        dc.fillRectangle(cx - 3, cy - 14, 6, 17);   // stroke
        dc.fillRectangle(cx - 3, cy + 7, 6, 6);      // dot

    } else if (sym == :stats) {
        // Stats: a small bar chart (three rising bars on a common baseline).
        dc.fillRectangle(cx - 11, cy + 2, 5, 9);
        dc.fillRectangle(cx - 3, cy - 4, 5, 15);
        dc.fillRectangle(cx + 5, cy - 11, 5, 22);

    } else if (sym == :check) {
        // Logged confirmation: a bold checkmark.
        dc.setPenWidth(4);
        dc.drawLine(cx - 10, cy + 1, cx - 2, cy + 9);
        dc.drawLine(cx - 2, cy + 9, cx + 11, cy - 9);
        dc.setPenWidth(1);
    }
}
