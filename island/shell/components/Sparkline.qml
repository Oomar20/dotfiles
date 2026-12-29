import QtQuick
import qs

Canvas {
    id: root
    property var values: []
    property color color: Theme.primary

    implicitWidth: 36
    implicitHeight: 14
    onValuesChanged: requestPaint()
    onColorChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const v = values;
        if (!v || v.length < 2)
            return;
        const n = 24, w = width, h = height - 2;
        const step = w / (n - 1), x0 = w - (v.length - 1) * step;
        ctx.beginPath();
        for (let i = 0; i < v.length; i++) {
            const x = x0 + i * step, y = 1 + h - v[i] * h;
            i === 0 ? ctx.moveTo(x, y) : ctx.lineTo(x, y);
        }
        ctx.lineWidth = 1.5;
        ctx.lineJoin = "round";
        ctx.strokeStyle = root.color;
        ctx.stroke();
    }
}
