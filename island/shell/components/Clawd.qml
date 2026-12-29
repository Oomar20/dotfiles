// Clawd, the little Claude Code mascot: the same drawing as in Claude's own
// apps, on a grid 12 wide and 8 tall (body 8x6, arms 2x2, square black eyes).
// `unit` is the size of one square; keep it a whole number so he stays sharp.
//
// He's a small puppet: the pose properties below place every part, and the
// moves animate them. While `busy` he gets out a laptop and works on it;
// otherwise he looks around, waves, stretches or dances; while `sleepy` he
// dozes, and `hovered` gets a wave. While `playing` is false he holds still,
// standing or (if `sleepy`) asleep.
import QtQuick

Item {
    id: root
    property real unit: 2
    property color color: "#d97757"
    property color shade: Qt.darker(color, 1.135)
    property bool busy: false
    property bool sleepy: false
    property bool hovered: false
    property bool playing: true

    // a little wider while the laptop is out
    implicitWidth: unit * (12 + 2 * Math.min(1, lap))
    implicitHeight: unit * 8

    // ---- pose, in units; all 0 = standing still
    property real hop: 0        // off the ground
    property real crouch: 0     // body sinks over the legs (0-2)
    property real squash: 0     // shorter and wider; below 0 = taller and thinner
    property real sway: 0       // sideways
    property real tilt: 0       // degrees, around the feet
    property real turn: 0       // -1 faces left, 1 faces right
    property real lookY: 0      // eyes down
    property real armL: 0       // raised
    property real armR: 0
    property real blink: 0      // 1 = eyes shut
    property real doze: 0       // 1 = asleep (eyes shut, curved)
    property real stride: 0     // steps taken, and how high the feet go
    property real strideAmt: 0
    property real drum: 0       // taps made, and how high the arms go
    property real drumAmt: 0
    property real reach: 0      // 1 = left arm across his front, to the laptop
    property real lap: 0        // the laptop: 1 = on the ground in front of him
    property real lid: 0        // ... and 1 = open
    property real snore: 0      // 0-1, one round of z's

    readonly property real _shut: Math.max(blink, doze)
    readonly property real _bob: strideAmt * 0.35 * Math.abs(Math.sin(2 * Math.PI * stride))
                                + drumAmt * 0.12 * Math.abs(Math.sin(2 * Math.PI * drum))
    readonly property real _bottom: 6 - hop - _bob + crouch
    readonly property real _height: 6 - squash
    readonly property real _top: _bottom - _height
    readonly property real _left: 2 - squash / 2
    readonly property real _width: 8 + squash

    function _wave(phase: real): real {
        return Math.max(0, Math.sin(2 * Math.PI * phase));
    }
    // the side he's turned away from is darker
    function _shaded(amount: real): color {
        const a = Math.max(0, Math.min(1, amount));
        return Qt.rgba(color.r + (shade.r - color.r) * a, color.g + (shade.g - color.g) * a, color.b + (shade.b - color.b) * a, color.a);
    }

    // a square-cornered part; antialiased so it can sit between two pixels
    component Part: Rectangle {
        property real ux: 0
        property real uy: 0
        property real uw: 1
        property real uh: 1
        x: ux * root.unit
        y: uy * root.unit
        width: uw * root.unit
        height: uh * root.unit
        color: root.color
        antialiasing: true
    }

    Item {
        width: root.unit * 12
        height: root.unit * 8
        x: root.sway * root.unit
        transform: Rotation { origin.x: root.unit * 6; origin.y: root.unit * 8; angle: root.tilt }

        // legs (parts reach a little into the body so no gap shows)
        Repeater {
            model: [[0, 0], [2, 0.5], [5, 0.25], [7, 0.75]]
            Part {
                required property var modelData
                required property int index
                readonly property real foot: 8 - root.hop - root.strideAmt * root._wave(root.stride + modelData[1])
                ux: root._left + modelData[0] * (root._width - 1) / 7
                uy: root._bottom - 0.5
                uh: Math.max(0.5, foot - uy)
                color: root._shaded(index === 0 ? root.turn : index === 3 ? -root.turn : 0)
            }
        }
        // right arm, behind him when he's at the laptop
        Part {
            uw: 2.5 - 0.5 * Math.abs(root.turn) * (1 - root.reach)
            ux: root._left + root._width - 0.5
            uy: root._top + 2 - root.armR - root.drumAmt * root._wave(root.drum + 0.5)
            uh: 2
            color: root._shaded(Math.max(-root.turn, root.reach))
        }
        // body
        Part { ux: root._left; uy: root._top; uw: root._width; uh: root._height }
        Part {
            visible: uw > 0.02
            uw: Math.abs(root.turn) * 1.5
            ux: root.turn > 0 ? root._left : root._left + root._width - uw
            uy: root._top
            uh: root._height
            color: root.shade
        }
        // left arm
        Part {
            uw: 2.5 - 0.5 * Math.abs(root.turn)
            ux: (root._left + 0.5 - uw) * (1 - root.reach) + (root._left + root._width - 0.5) * root.reach
            uy: root._top + 2 - root.armL - root.drumAmt * root._wave(root.drum)
            uh: 2
            color: root._shaded(root.turn * (1 - root.reach))
        }
        // eyes: square, a flat line when shut, curved up at the ends when asleep
        Repeater {
            model: 2
            Item {
                id: eye
                required property int index
                readonly property real w: 1 + 0.5 * root._shut
                readonly property real h: 1 - 0.5 * root._shut
                readonly property real cx: root._left + (index === 0 ? 1.5 + root.turn * (root.turn > 0 ? 1.5 : 1)
                                                                     : root._width - 1.5 + root.turn * (root.turn > 0 ? 1 : 1.5))
                                           - root.turn * root._shut * 0.25
                readonly property real cy: root._top + 1.5 + root.lookY + root._shut * 0.25 + root.doze
                Part { ux: eye.cx - eye.w / 2; uy: eye.cy - eye.h / 2; uw: eye.w; uh: eye.h; color: "black" }
                Repeater {
                    model: root.doze > 0.5 ? 2 : 0
                    Part {
                        required property int index
                        ux: eye.cx + (index === 0 ? -0.75 : 0.25)
                        uy: eye.cy - 0.25 - uh
                        uw: 0.5
                        uh: root.doze - 0.5
                        color: "black"
                    }
                }
            }
        }
    }

    // the laptop, from the side: he sits left of it and the screen faces him
    Item {
        visible: root.lap > 0
        opacity: Math.min(1, root.lap * 2)
        y: -3 * (1 - root.lap) * root.unit
        Part { ux: 8.5; uy: 7.5; uw: 3.5; uh: 0.5; color: "#b4b4b4" }
        Item {
            x: 11.75 * root.unit
            y: 7.5 * root.unit
            rotation: -180 + 112 * root.lid
            Part { uy: -0.5; uw: 4; uh: 1; color: "#8b8b8b" }
            Part {
                ux: 0.4; uy: -0.5; uw: 3.3; uh: 0.5
                color: "#d5f1ff"
                // the screen flickers a little as he types
                opacity: root.lid * (0.85 + 0.15 * Math.cos(2 * Math.PI * root.drum * 0.5))
            }
        }
    }

    // z's, drifting up one after the other
    Repeater {
        model: root.snore > 0 && root.snore < 1 ? 2 : 0
        Item {
            id: zed
            required property int index
            readonly property real t: Math.max(0, Math.min(1, (root.snore - index * 0.3) / 0.7))
            x: (7.6 + index * 2.6 + t * 0.8) * root.unit
            y: (-1.6 - t * 2.4) * root.unit
            opacity: Math.sin(Math.PI * t)
            Repeater {
                // [x, y, width] in half units
                model: [[0, 0, 4], [2, 1, 1.5], [1.25, 2, 1.5], [0.5, 3, 1.5], [0, 4, 4]]
                Part {
                    required property var modelData
                    ux: modelData[0] / 2
                    uy: modelData[1] / 2
                    uw: modelData[2] / 2
                    uh: 0.5
                    color: "#a5a5a5"
                }
            }
        }
    }

    // ---- moves; each one starts and ends standing still
    component Ease: NumberAnimation {
        target: root
        duration: 220
        easing.type: Easing.InOutSine
    }
    component Hold: PauseAnimation {}

    SequentialAnimation {
        id: hopMove
        ParallelAnimation {
            Ease { property: "squash"; to: 1; duration: 150; easing.type: Easing.OutQuad }
            Ease { property: "crouch"; to: 0.6; duration: 150; easing.type: Easing.OutQuad }
        }
        ParallelAnimation {
            Ease { property: "hop"; to: 2.6; duration: 230; easing.type: Easing.OutQuad }
            Ease { property: "squash"; to: -0.5; duration: 160 }
            Ease { property: "crouch"; to: 0; duration: 120 }
            Ease { property: "armL"; to: 1.4; duration: 230 }
            Ease { property: "armR"; to: 1.4; duration: 230 }
        }
        ParallelAnimation {
            Ease { property: "hop"; to: 0; duration: 210; easing.type: Easing.InQuad }
            Ease { property: "squash"; to: 0; duration: 210 }
        }
        ParallelAnimation {
            Ease { property: "squash"; to: 0.9; duration: 80; easing.type: Easing.OutQuad }
            Ease { property: "crouch"; to: 0.5; duration: 80; easing.type: Easing.OutQuad }
            Ease { property: "armL"; to: -0.5; duration: 100 }
            Ease { property: "armR"; to: -0.5; duration: 100 }
        }
        ParallelAnimation {
            Ease { property: "squash"; to: 0; duration: 320; easing.type: Easing.OutBack }
            Ease { property: "crouch"; to: 0; duration: 260; easing.type: Easing.OutQuad }
            Ease { property: "armL"; to: 0; duration: 320; easing.type: Easing.OutBack }
            Ease { property: "armR"; to: 0; duration: 320; easing.type: Easing.OutBack }
        }
    }

    SequentialAnimation {
        id: waveMove
        ParallelAnimation {
            Ease { property: "armR"; to: 3.2; duration: 260; easing.type: Easing.OutBack }
            Ease { property: "tilt"; to: -4; duration: 260 }
            Ease { property: "armL"; to: -0.5; duration: 260 }
        }
        SequentialAnimation {
            loops: 3
            Ease { property: "armR"; to: 1.6; duration: 150 }
            Ease { property: "armR"; to: 3.2; duration: 150 }
        }
        Hold { duration: 120 }
        ParallelAnimation {
            Ease { property: "armR"; to: 0; duration: 300 }
            Ease { property: "armL"; to: 0; duration: 300 }
            Ease { property: "tilt"; to: 0; duration: 300 }
        }
    }

    // a short walk: right, left, and back to the middle
    SequentialAnimation {
        id: walkMove
        PropertyAction { target: root; property: "stride"; value: 0 }
        ParallelAnimation {
            Ease { property: "stride"; to: 6; duration: 3000; easing.type: Easing.Linear }
            SequentialAnimation {
                Ease { property: "strideAmt"; to: 1; duration: 200 }
                Hold { duration: 2500 }
                Ease { property: "strideAmt"; to: 0; duration: 300 }
            }
            SequentialAnimation {
                Ease { property: "turn"; to: 1; duration: 240 }
                Hold { duration: 510 }
                Ease { property: "turn"; to: -1; duration: 360 }
                Hold { duration: 1000 }
                Ease { property: "turn"; to: 1; duration: 360 }
                Hold { duration: 230 }
                Ease { property: "turn"; to: 0; duration: 300 }
            }
            SequentialAnimation {
                Ease { property: "sway"; to: 1.5; duration: 900 }
                Ease { property: "sway"; to: -1.5; duration: 1300 }
                Ease { property: "sway"; to: 0; duration: 800 }
            }
        }
    }

    SequentialAnimation {
        id: danceMove
        SequentialAnimation {
            loops: 3
            ParallelAnimation {
                Ease { property: "tilt"; to: 7; duration: 260 }
                Ease { property: "sway"; to: 0.6; duration: 260 }
                Ease { property: "armL"; to: 2.6; duration: 260 }
                Ease { property: "armR"; to: -0.8; duration: 260 }
                SequentialAnimation {
                    Ease { property: "crouch"; to: 0; duration: 130 }
                    Ease { property: "crouch"; to: 0.7; duration: 130 }
                }
            }
            ParallelAnimation {
                Ease { property: "tilt"; to: -7; duration: 260 }
                Ease { property: "sway"; to: -0.6; duration: 260 }
                Ease { property: "armL"; to: -0.8; duration: 260 }
                Ease { property: "armR"; to: 2.6; duration: 260 }
                SequentialAnimation {
                    Ease { property: "crouch"; to: 0; duration: 130 }
                    Ease { property: "crouch"; to: 0.7; duration: 130 }
                }
            }
        }
        ParallelAnimation {
            Ease { property: "tilt"; to: 0; duration: 280 }
            Ease { property: "sway"; to: 0; duration: 280 }
            Ease { property: "armL"; to: 0; duration: 280 }
            Ease { property: "armR"; to: 0; duration: 280 }
            Ease { property: "crouch"; to: 0; duration: 280 }
        }
    }

    SequentialAnimation {
        id: lookMove
        Ease { property: "turn"; to: -1; duration: 320 }
        Hold { duration: 650 }
        Ease { property: "turn"; to: 1; duration: 480 }
        Hold { duration: 650 }
        Ease { property: "turn"; to: 0; duration: 320 }
    }

    SequentialAnimation {
        id: stretchMove
        ParallelAnimation {
            Ease { property: "squash"; to: 0.8; duration: 300 }
            Ease { property: "crouch"; to: 0.6; duration: 300 }
            Ease { property: "armL"; to: -0.8; duration: 300 }
            Ease { property: "armR"; to: -0.8; duration: 300 }
            Ease { property: "blink"; to: 1; duration: 200 }
        }
        ParallelAnimation {
            Ease { property: "squash"; to: -1.2; duration: 520 }
            Ease { property: "crouch"; to: 0; duration: 520 }
            Ease { property: "armL"; to: 3; duration: 520 }
            Ease { property: "armR"; to: 3; duration: 520 }
        }
        Ease { property: "tilt"; to: 4; duration: 300 }
        Ease { property: "tilt"; to: -4; duration: 480 }
        ParallelAnimation {
            Ease { property: "tilt"; to: 0; duration: 300 }
            Ease { property: "squash"; to: 0; duration: 420; easing.type: Easing.OutBack }
            Ease { property: "armL"; to: 0; duration: 420; easing.type: Easing.OutBack }
            Ease { property: "armR"; to: 0; duration: 420; easing.type: Easing.OutBack }
            Ease { property: "blink"; to: 0; duration: 200 }
        }
    }

    // ---- working: getting the laptop out, moves that start and end typing
    // pose (see Typing), and putting it away again
    component Typing: ParallelAnimation {
        id: typing
        property int duration: 300
        Ease { property: "turn"; to: 1; duration: typing.duration }
        Ease { property: "sway"; to: -2; duration: typing.duration }
        Ease { property: "crouch"; to: 1; duration: typing.duration }
        Ease { property: "reach"; to: 1; duration: typing.duration }
        Ease { property: "lookY"; to: 0.5; duration: typing.duration }
        Ease { property: "armL"; to: -2; duration: typing.duration }
        Ease { property: "armR"; to: -2; duration: typing.duration }
        Ease { property: "tilt"; to: 0; duration: typing.duration }
        Ease { property: "squash"; to: 0; duration: typing.duration }
        Ease { property: "drumAmt"; to: 0; duration: typing.duration }
        Ease { property: "lap"; to: 1; duration: typing.duration }
        Ease { property: "lid"; to: 1; duration: typing.duration }
    }
    // `taps` quick taps on the keys
    component Taps: SequentialAnimation {
        id: run
        property real taps: 6
        readonly property int ms: taps * 210
        PropertyAction { target: root; property: "drum"; value: 0 }
        ParallelAnimation {
            Ease { property: "drum"; to: run.taps; duration: run.ms; easing.type: Easing.Linear }
            SequentialAnimation {
                Ease { property: "drumAmt"; to: 1.5; duration: 140 }
                Hold { duration: run.ms - 300 }
                Ease { property: "drumAmt"; to: 0; duration: 160 }
            }
        }
    }

    SequentialAnimation {
        id: openMove
        // steps aside and holds it up, sets it down, opens it
        ParallelAnimation {
            Ease { property: "sway"; to: -2; duration: 420 }
            Ease { property: "turn"; to: 1; duration: 420 }
            Ease { property: "armR"; to: 1; duration: 420 }
            Ease { property: "lap"; to: 0.35; duration: 420 }
        }
        Hold { duration: 120 }
        ParallelAnimation {
            Ease { property: "lap"; to: 1; duration: 380; easing.type: Easing.OutBounce }
            Ease { property: "armR"; to: -2; duration: 300; easing.type: Easing.InQuad }
            Ease { property: "crouch"; to: 1; duration: 380 }
            Ease { property: "lookY"; to: 0.5; duration: 380 }
        }
        ParallelAnimation {
            Ease { property: "lid"; to: 1; duration: 620; easing.type: Easing.OutBack; easing.overshoot: 0.8 }
            SequentialAnimation {
                Ease { property: "armR"; to: 0; duration: 340 }
                Ease { property: "armR"; to: -2; duration: 280 }
            }
            Ease { property: "reach"; to: 1; duration: 620 }
            Ease { property: "armL"; to: -2; duration: 620 }
        }
        Taps { taps: 8 }
    }
    SequentialAnimation {
        id: typeMove
        Typing { duration: 160 }
        Taps { taps: 9 }
        Hold { duration: 260 }
        Taps { taps: 4 }
        Hold { duration: 420 }
        Taps { taps: 11 }
    }
    // stops to read the screen, line by line
    SequentialAnimation {
        id: readMove
        Typing { duration: 160 }
        SequentialAnimation {
            loops: 2
            Ease { property: "lookY"; to: -0.25; duration: 260 }
            Hold { duration: 350 }
            Ease { property: "lookY"; to: 0.5; duration: 1100 }
        }
        Taps { taps: 5 }
    }
    // looks away to think, then it comes to him
    SequentialAnimation {
        id: thinkMove
        ParallelAnimation {
            Ease { property: "turn"; to: -0.6; duration: 420 }
            Ease { property: "lookY"; to: -0.5; duration: 420 }
            Ease { property: "tilt"; to: -3; duration: 420 }
        }
        Hold { duration: 1100 }
        ParallelAnimation {
            Ease { property: "turn"; to: 1; duration: 260 }
            Ease { property: "tilt"; to: 0; duration: 260 }
            SequentialAnimation {
                Ease { property: "crouch"; to: 0; duration: 150; easing.type: Easing.OutQuad }
                Ease { property: "crouch"; to: 1; duration: 190; easing.type: Easing.InQuad }
            }
        }
        Typing { duration: 160 }
        Taps { taps: 12 }
    }
    // it worked: both arms up
    SequentialAnimation {
        id: cheerMove
        ParallelAnimation {
            Ease { property: "turn"; to: 0; duration: 240 }
            Ease { property: "reach"; to: 0; duration: 240 }
            Ease { property: "lookY"; to: 0; duration: 240 }
        }
        SequentialAnimation {
            loops: 3
            ParallelAnimation {
                Ease { property: "armL"; to: 2.6; duration: 170; easing.type: Easing.OutQuad }
                Ease { property: "armR"; to: 2.6; duration: 170; easing.type: Easing.OutQuad }
                Ease { property: "crouch"; to: 0; duration: 170; easing.type: Easing.OutQuad }
            }
            ParallelAnimation {
                Ease { property: "armL"; to: 1; duration: 170; easing.type: Easing.InQuad }
                Ease { property: "armR"; to: 1; duration: 170; easing.type: Easing.InQuad }
                Ease { property: "crouch"; to: 0.8; duration: 170; easing.type: Easing.InQuad }
            }
        }
        Typing { duration: 320 }
        Taps { taps: 5 }
    }
    // looks up from the laptop to wave
    SequentialAnimation {
        id: deskWaveMove
        ParallelAnimation {
            Ease { property: "turn"; to: 0; duration: 240 }
            Ease { property: "reach"; to: 0; duration: 240 }
            Ease { property: "lookY"; to: 0; duration: 240 }
            Ease { property: "drumAmt"; to: 0; duration: 160 }
            Ease { property: "armL"; to: 3; duration: 300; easing.type: Easing.OutBack }
            Ease { property: "armR"; to: -2; duration: 240 }
            Ease { property: "crouch"; to: 0.5; duration: 240 }
            Ease { property: "tilt"; to: 3; duration: 240 }
            Ease { property: "lap"; to: 1; duration: 240 }
            Ease { property: "lid"; to: 1; duration: 240 }
        }
        SequentialAnimation {
            loops: 3
            Ease { property: "armL"; to: 1.4; duration: 150 }
            Ease { property: "armL"; to: 3; duration: 150 }
        }
        Typing { duration: 340 }
    }
    SequentialAnimation {
        id: packMove
        ParallelAnimation {
            Ease { property: "lid"; to: 0; duration: 420; easing.type: Easing.InQuad }
            Ease { property: "drumAmt"; to: 0; duration: 160 }
            Ease { property: "reach"; to: 0; duration: 420 }
            Ease { property: "armL"; to: 0; duration: 420 }
        }
        ParallelAnimation {
            Ease { property: "lap"; to: 0; duration: 380 }
            Ease { property: "armR"; to: 0.8; duration: 380 }
            Ease { property: "crouch"; to: 0; duration: 380 }
            Ease { property: "lookY"; to: 0; duration: 380 }
        }
        ParallelAnimation {
            Ease { property: "sway"; to: 0; duration: 340 }
            Ease { property: "turn"; to: 0; duration: 340 }
            Ease { property: "tilt"; to: 0; duration: 340 }
            Ease { property: "squash"; to: 0; duration: 340 }
            Ease { property: "armR"; to: 0; duration: 340 }
        }
    }

    // falling asleep, then breathing until something wakes him
    SequentialAnimation {
        id: sleepMove
        Ease { property: "blink"; to: 0.8; duration: 500 }
        Ease { property: "blink"; to: 0.2; duration: 300 }
        ParallelAnimation {
            Ease { property: "doze"; to: 1; duration: 900 }
            Ease { property: "crouch"; to: 1; duration: 900 }
            Ease { property: "armL"; to: -0.5; duration: 900 }
            Ease { property: "armR"; to: -0.5; duration: 900 }
        }
        PropertyAction { target: root; property: "blink"; value: 0 }
        SequentialAnimation {
            loops: Animation.Infinite
            ParallelAnimation {
                SequentialAnimation {
                    Ease { property: "squash"; to: -0.5; duration: 1100 }
                    Ease { property: "squash"; to: 0.25; duration: 1500 }
                }
                SequentialAnimation {
                    Hold { duration: 500 }
                    Ease { property: "snore"; from: 0; to: 1; duration: 2600; easing.type: Easing.Linear }
                }
            }
            Hold { duration: 2400 }
        }
    }

    // the same without the breathing: asleep while nobody's watching
    SequentialAnimation {
        id: nodMove
        ParallelAnimation {
            Ease { property: "doze"; to: 1; duration: 900 }
            Ease { property: "crouch"; to: 1; duration: 900 }
            Ease { property: "armL"; to: -0.5; duration: 900 }
            Ease { property: "armR"; to: -0.5; duration: 900 }
            Ease { property: "squash"; to: 0; duration: 900 }
            Ease { property: "snore"; to: 0; duration: 1 }
        }
    }

    // ---- choosing what to do
    readonly property bool _on: playing && visible
    readonly property bool _asleep: sleepy && !busy && !hovered
    readonly property var _busyMoves: [typeMove, typeMove, readMove, thinkMove, cheerMove]
    readonly property var _calmMoves: [lookMove, waveMove, stretchMove, walkMove, hopMove, danceMove]
    property Animation _move: null
    property Animation _next: null

    // stop whatever he's doing, stand up straight, then do `move` (or rest)
    function _switchTo(move: Animation): void {
        rest.stop();
        if (_move)
            _move.stop();
        _move = null;
        _next = move;
        settle.restart();
    }
    function _start(move: Animation): void {
        _move = move;
        move.restart();
    }
    // break off what he's doing and go straight into `move`
    function _cutTo(move: Animation): void {
        rest.stop();
        settle.stop();
        if (_move)
            _move.stop();
        _start(move);
    }
    function _pick(): Animation {
        if (busy && lid < 1)
            return openMove;
        if (!busy && lap > 0)
            return packMove;
        const all = busy ? _busyMoves : _calmMoves;
        const others = all.filter(m => m !== _move);
        return others[Math.floor(Math.random() * others.length)];
    }

    // already asleep: stay that way, only the breathing stops or starts
    on_OnChanged: {
        if (_asleep && doze === 1)
            _cutTo(_on ? sleepMove : nodMove);
        else
            _switchTo(!_on && _asleep ? nodMove : null);
    }
    // falling asleep waits for the current move to end (see rest)
    on_AsleepChanged: {
        if (!_on)
            _switchTo(_asleep ? nodMove : null);
        else if (!_asleep && !busy && !hovered)
            _switchTo(hopMove);
    }
    onBusyChanged: {
        if (_on && busy)
            _switchTo(openMove);
        else if (_on && lap > 0)
            _cutTo(packMove);
    }
    onHoveredChanged: {
        if (!_on || !hovered)
            return;
        if (!busy)
            _switchTo(waveMove);
        else if (lid === 1)     // not while he's still setting up
            _cutTo(deskWaveMove);
    }

    ParallelAnimation {
        id: settle
        Ease { property: "hop"; to: 0; duration: 180 }
        Ease { property: "crouch"; to: 0; duration: 180 }
        Ease { property: "squash"; to: 0; duration: 180 }
        Ease { property: "sway"; to: 0; duration: 180 }
        Ease { property: "tilt"; to: 0; duration: 180 }
        Ease { property: "turn"; to: 0; duration: 180 }
        Ease { property: "lookY"; to: 0; duration: 180 }
        Ease { property: "armL"; to: 0; duration: 180 }
        Ease { property: "armR"; to: 0; duration: 180 }
        Ease { property: "blink"; to: 0; duration: 180 }
        Ease { property: "doze"; to: 0; duration: 180 }
        Ease { property: "strideAmt"; to: 0; duration: 180 }
        Ease { property: "drumAmt"; to: 0; duration: 180 }
        Ease { property: "reach"; to: 0; duration: 180 }
        Ease { property: "lap"; to: 0; duration: 180 }
        Ease { property: "lid"; to: 0; duration: 180 }
        Ease { property: "snore"; to: 0; duration: 1 }
        onFinished: {
            const move = root._next;
            root._next = null;
            if (move && (root._on || move === nodMove && root._asleep))
                root._start(move);
            else
                rest.restart();
        }
    }
    Connections {
        target: root._move
        function onFinished() { rest.restart(); }
    }
    // a pause between moves, shorter while busy
    Timer {
        id: rest
        running: true
        interval: 1500
        onTriggered: {
            if (!root._on) {
                if (root._asleep && root.doze < 1)
                    root._switchTo(nodMove);
                return;
            }
            root._start(root._asleep ? sleepMove : root._pick());
            interval = root.busy ? 500 + Math.random() * 1400 : 5000 + Math.random() * 6000;
        }
    }

    // blinking goes on by itself, sometimes twice in a row
    SequentialAnimation {
        id: blinkOnce
        Ease { property: "blink"; to: 1; duration: 70 }
        Hold { duration: 50 }
        Ease { property: "blink"; to: 0; duration: 110 }
    }
    Timer {
        running: root._on && !root._asleep
        repeat: true
        interval: 3200
        onTriggered: {
            interval = Math.random() < 0.2 ? 320 : 2600 + Math.random() * 3400;
            if (root._move !== stretchMove || !stretchMove.running)
                blinkOnce.restart();
        }
    }
}
