// Square, solid, full-width taskbar with the T1550 start menu.
// theme.sh puts the apps to pin in place of LAUNCHERS.
const launchers = ["org.kde.plasma.kickoff", "org.kde.plasma.kicker", "org.kde.plasma.kickerdash", "org.t1550.launcher"];
for (const panel of panels()) {
    const old = panel.widgets().filter(w => launchers.includes(w.type));
    if (old.length === 0) continue;
    panel.floating = false;
    panel.opacity = "opaque";
    panel.lengthMode = "fill";
    if (panel.height < 52) panel.height = 52;
    if (old[0].type !== "org.t1550.launcher") {
        const first = old[0].index;
        old.forEach(w => w.remove());
        const start = panel.addWidget("org.t1550.launcher");
        start.index = first;
    }
    for (const tasks of panel.widgets("org.kde.plasma.icontasks")) {
        tasks.currentConfigGroup = ["General"];
        tasks.writeConfig("launchers", LAUNCHERS);
    }
}
