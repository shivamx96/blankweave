#!/usr/bin/env bash
set -euo pipefail
repository=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
python3 - "$repository" <<'PY'
import pathlib,re,sys
root=pathlib.Path(sys.argv[1])
# Theme owns palette fallbacks/high-contrast substitutions. No other hex literals.
hex_allowlist={"Theme.qml"}
# ListView's zero-duration highlight intentionally never animates selection.
duration_allowlist={("Settings/SettingsComboBox.qml", "highlightMoveDuration: 0"),("Launcher/ApplicationLauncher.qml", "highlightMoveDuration: 0")}
for p in (root/"defaults/quickshell").rglob("*.qml"):
    name=str(p.relative_to(root/"defaults/quickshell"))
    for line in p.read_text().splitlines():
        assert not re.search(r'#[0-9a-fA-F]{3,8}\b',line) or name in hex_allowlist,(name,line)
        if re.search(r'\b(?:duration|\w+Duration):',line,re.I):
            assert "motionDuration" in line or (name,line.strip()) in duration_allowlist,(name,line)
# An animated state fill must not fade to "transparent": Qt's transparent is
# transparent black, so the fade passes through grey (it read as a second,
# stuck hover in the bar). Fade to theme.stateFillClear instead.
for p in (root/"defaults/quickshell").rglob("*.qml"):
    name=str(p.relative_to(root/"defaults/quickshell"))
    lines=p.read_text().splitlines()
    for i,line in enumerate(lines):
        m=re.match(r'(\s*)color:',line)
        if not m: continue
        indent=m.group(1); expr=[line]; j=i+1
        while j<len(lines) and re.match(re.escape(indent)+r'\s+[?:]',lines[j]):
            expr.append(lines[j]); j+=1
        if '"transparent"' not in "\n".join(expr): continue
        k=j
        while k<len(lines) and (lines[k].startswith(indent) and not lines[k].startswith(indent[:-4]+"}")) and k<j+40:
            assert not (lines[k].startswith(indent+"Behavior on color") ), (name, i+1, "animated fill fades to transparent")
            k+=1
# Hyprland closes an open bar panel when an overlay surface unmaps, so every
# overlay toast leaves the decision to OverlayHold.
for p in (root/"defaults/quickshell/Modules").glob("*.qml"):
    text=p.read_text()
    if "WlrLayer.Overlay" in text:
        assert "OverlayHold {" in text and "visible: hold.mapped" in text,(p.name,"overlay toast without OverlayHold")
brightness=(root/"defaults/quickshell/Services/DisplayBrightness.qml").read_text()
assert not re.search(r'(reportedModel|serial)\s*===?\s*["\']',brightness)
assert "LG HDR 4K" not in brightness and "27UL850" not in brightness
widget=(root/"defaults/quickshell/Modules/BrightnessWidget.qml").read_text()
assert "visible: display.available" not in widget
assert "Brightness is not available for this display" in widget
for name in ["Audio","Brightness","Bluetooth","Network","Notification","Battery"]:
    assert "iconMark:" in (root/f"defaults/quickshell/Modules/{name}Widget.qml").read_text()
assert "VectorMark {" in (root/"defaults/quickshell/Components/WidgetFrame.qml").read_text()
print("QML style/capability scans passed.")
PY
