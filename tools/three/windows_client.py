"""Shared Windows archive layout for playtest releases and isolated client checks."""
import zipfile

from restore_rtx import ENGINE as RTX_ENGINE, FILES as RTX_FILES, ROOT, present as rtx_verified

GODOT = ROOT / 'run/godot/Godot_v4.4.1-stable_win64.exe'
RTX_GODOT = RTX_ENGINE / 'godot.windows.editor.x86_64.exe'


def add_tree(z, source, target, predicate=lambda p: True):
    # Keep volatile sidecars together so one HTTP range can update hundreds
    # of them without transferring the large textures and audio between them.
    sidecars = {'.uid', '.import', '.md5'}
    for p in sorted(source.rglob('*'), key=lambda p: (p.suffix not in sidecars, p)):
        if p.is_file() and p.suffix != '.tmp' and predicate(p):
            z.write(p, target + '/' + p.relative_to(source).as_posix())


def write_client(archive, project, rtx_project):
    if not rtx_verified():
        raise RuntimeError('The verified NVIDIA runtime is required for Windows client releases.')
    with zipfile.ZipFile(archive, 'w', zipfile.ZIP_DEFLATED, compresslevel=2) as z:
        z.write(GODOT, 'godot.exe')
        for folder in ('assets', 'scripts', 'runtime3d'):
            add_tree(z, project / folder, 'game/' + folder)
        add_tree(z, project / '.godot/imported', 'game/.godot/imported')
        z.write(project / '.godot/global_script_class_cache.cfg', 'game/.godot/global_script_class_cache.cfg')
        for name in ('main.tscn', 'project.godot'):
            z.write(project / name, 'game/' + name)
        for name in RTX_FILES:
            z.write(RTX_ENGINE / name, 'rtx-engine/' + name)
        # Each runtime has its own import sidecars and cache. The launcher
        # supplies common assets from game/ only where rtx-game/ lacks them.
        add_tree(z, rtx_project / '.godot/imported', 'rtx-game/.godot/imported')
        for folder in ('assets', 'scripts', 'runtime3d'):
            add_tree(z, rtx_project / folder, 'rtx-game/' + folder,
                     lambda p: p.suffix in ('.import', '.uid') or not (project / p.relative_to(rtx_project)).is_file())
        for name in ('.godot/global_script_class_cache.cfg', '.godot/uid_cache.bin', 'main.tscn', 'project.godot'):
            z.write(rtx_project / name, 'rtx-game/' + name)
