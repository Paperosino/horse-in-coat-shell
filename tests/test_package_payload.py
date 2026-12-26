"""The real Arch package() refuses an incomplete private runtime."""
import os, shutil, subprocess, tempfile, unittest, hashlib, json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
class PackagePayload(unittest.TestCase):
 def setUp(self):
  tmp=tempfile.TemporaryDirectory(prefix='hics package payload ');self.addCleanup(tmp.cleanup);self.base=Path(tmp.name)
  self.source=self.base/'fixture';self.package=self.base/'pkg';self.start=self.base/'build';(self.start/'src/hics').mkdir(parents=True)
  (self.source/'usr/bin').mkdir(parents=True,exist_ok=True)
  eq=self.source/'usr/bin/hics-equalizer'
  eq.write_text('fixture')
  eq.chmod(0o755)
  shutil.copy2(eq,eq.with_name('hics-shortcut-privacy'))
  service=self.source/'usr/lib/systemd/user/hics-equalizer.service'
  service.parent.mkdir(parents=True,exist_ok=True)
  service.write_text('fixture')
  service.with_name('hics-palette-bridge.service').write_text('fixture')
  self.payload=('shell/assets/healing_startup.py','shell/assets/self_healing.py','shell/services/SelfHealing.qml','shell/assets/sound_themes.py','shell/components/CuePlayer.qml','shell/modules/nexus/common/SoundLibrary.qml','shell/assets/sounds/NOTICE','shell/assets/sounds/dew/login.wav','shell/assets/sounds/gnome/hum.ogg','shell/assets/sounds/ocean/desktop-login.oga','shell/assets/ocr.py','shell/assets/stage.py','shell/assets/palette_bridge.py','shell/services/DesktopFeedback.qml','shell/services/FeedbackSchema.js','shell/modules/NightLight.qml','shell/modules/InterfaceSounds.qml','shell/modules/nexus/pages/DailyPage.qml','shell/modules/onboarding/TourCamera.qml','shell/modules/onboarding/ActionDemo.qml','shell/assets/hyprland/plain.lua','shell/assets/hyprland/plain-bindings.lua','shell/modules/launcher/ExtensionSearch.qml','shell/services/Skin.qml','shell/services/Radio.qml','shell/modules/Chalk.qml','shell/modules/extensions/DesktopCard.qml','shell/services/DesktopWidgets.qml','shell/modules/launcher/services/Actions.qml','shell/modules/nexus/pages/ShortcutEditorPage.qml','shell/modules/areapicker/RopeFrame.qml','qs/bin/hics-qs','qs/lib/libQt6Core.so.6','qs/lib/libQt6Concurrent.so.6','qs/lib/libjemalloc.so.2','qs/licenses/jemalloc-BSD-2-Clause','qs/lib/qt6/plugins/sqldrivers/libqsqlibase.so','qs/lib/qt6/plugins/sqldrivers/libqsqlmysql.so','qs/lib/qt6/plugins/sqldrivers/libqsqlodbc.so','qs/lib/qt6/plugins/sqldrivers/libqsqlpsql.so','qs/lib/qt6/plugins/sqldrivers/libqsqlite.so','qs/licenses/libfbclient/LICENSE','qs/licenses/postgresql-libs/COPYRIGHT','qs/hics-qt-patches.json','qs/hics-quickshell-patches.json','shell/shell.qml','shell/recovery/shell.qml')
  for name in self.payload:
   p=self.source/'usr/share/hics'/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_text('fixture');p.chmod(0o755 if name.endswith('hics-qs') else 0o644)
  self.admin_payload=('usr/share/wayland-sessions/hics-plain.desktop','usr/share/hics/xwayland/Xwayland','usr/share/hics/shell/assets/xwayland_auth.py','usr/share/hics/shell/assets/root_appearance.py','usr/share/hics/shell/assets/gtk_theme.py','usr/share/hics/shell/assets/session_bootstrap.py','usr/lib/qt/plugins/platformthemes/libhics-qt5-theme.so','usr/lib/qt6/plugins/platformthemes/libhics-qt6-theme.so','etc/pam.d/hics-root-appearance','etc/security/hics-root-appearance.conf')
  for name in self.admin_payload:
   p=self.source/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_text('fixture');p.chmod(0o755 if name.endswith('Xwayland') else 0o644)
  backend=self.start/'portal-backend-build/build/xdg-desktop-portal-hyprland';backend.parent.mkdir(parents=True);backend.write_text('fixture')
  license=self.start/'portal-backend-build/xdph/LICENSE';license.parent.mkdir(parents=True);license.write_text('fixture license')
  override=self.start/'src/hics/distribution/systemd/user/xdg-desktop-portal-hyprland.service.d/60-hics-portal-backend.conf'
  override.parent.mkdir(parents=True);override.write_text('[Service]\nExecStart=/usr/share/hics/portal/xdg-desktop-portal-hyprland\n')
  helper=self.start/'src/hics/distribution';helper.mkdir(exist_ok=True)
  shutil.copy2(ROOT/'distribution/apply_qt_runtime_patches.py',helper/'apply_qt_runtime_patches.py')
  shutil.copy2(ROOT/'distribution/apply_quickshell_patches.py',helper/'apply_quickshell_patches.py')
  shutil.copytree(ROOT/'distribution/patches',helper/'patches')
  shutil.copytree(ROOT/'distribution/initcpio',helper/'initcpio')
  (helper/'bin').mkdir()
  (helper/'systemd/system').mkdir(parents=True)
  for name in ('bin/hics-svc-reconcile','hics-services.tsv','bin/hics-update-guard','systemd/system/hics-update-guard.service'):
   shutil.copy2(ROOT/'distribution'/name,helper/name)
  native=self.source/'usr/share/hics/native'
  native.mkdir()
  shutil.copy2('/usr/lib/libm.so.6',native/'fixture.so')
  root=self.source/'usr/share/hics/qs'
  for alias in (root/'lib').glob('libQt6*.so.6'):
   real=alias.rename(str(alias)+'.12.1')
   alias.symlink_to(real.name)
  (root/'hics-qt-patches.json').write_text(json.dumps({'qtVersion':'6.12.1','files':{
   'lib/libQt6Core.so.6.12.1':hashlib.sha256((root/'lib/libQt6Core.so.6').read_bytes()).hexdigest()},'symlinks':{}}))
  patches=tuple(p.name for p in sorted((helper/'patches').glob('quickshell-v0.3.2-*.patch')))
  (root/'hics-quickshell-patches.json').write_text(json.dumps({'version':'0.3.2','archiveSha256':'946a27e2a276917a03c1079e5c60971af84ece73088c3661dee455d92eb420f7','patches':{p:hashlib.sha256((helper/'patches'/p).read_bytes()).hexdigest() for p in patches},'executableSha256':hashlib.sha256((root/'bin/hics-qs').read_bytes()).hexdigest(),'allocator':{'kind':'jemalloc','path':'lib/libjemalloc.so.2','sha256':hashlib.sha256((root/'lib/libjemalloc.so.2').read_bytes()).hexdigest()}}))
 def run_package(self):
  if self.package.exists():shutil.rmtree(self.package)
  self.package.mkdir()
  env=dict(os.environ,startdir=str(self.start),pkgdir=str(self.package),HICS_PAYLOAD_FIXTURE=str(self.source),HICS_VALIDATED=str(self.base/'validated'))
  script='''source "$1"
cmake() { cp -a "$HICS_PAYLOAD_FIXTURE/." "$pkgdir/"; }
python() { if [[ $1 == distribution/apply_qt_runtime_patches.py || $1 == distribution/apply_quickshell_patches.py ]]; then command python "$@"; else touch "$HICS_VALIDATED"; fi; }
error() { printf '%s\\n' "$*" >&2; }
package
'''
  return subprocess.run(['bash','-e','-c',script,'_',str(ROOT/'packaging/arch/PKGBUILD')],env=env,capture_output=True,text=True,timeout=5)
 def test_each_missing_runtime_component_stops_packaging_before_native_validation(self):
  for name in self.payload:
   with self.subTest(component=name):
    p=self.source/'usr/share/hics'/name;backup=p.rename(str(p)+'.missing')
    result=self.run_package();self.assertNotEqual(result.returncode,0);self.assertIn(name,result.stderr);self.assertFalse((self.base/'validated').exists())
    backup.rename(p)
 def test_complete_payload_reaches_native_validation_but_nonexecutable_runtime_does_not(self):
  result=self.run_package();self.assertEqual(result.returncode,0,result.stderr);(self.base/'validated').unlink()
  (self.source/'usr/share/hics/qs/bin/hics-qs').chmod(0o644)
  result=self.run_package();self.assertNotEqual(result.returncode,0);self.assertIn('not executable',result.stderr);self.assertFalse((self.base/'validated').exists())
 def test_unresolved_native_dependency_stops_packaging(self):
  from unittest.mock import patch
  ldd=self.base/'ldd'
  ldd.write_text('#!/bin/sh\necho "libmissing.so.4 => not found"\n')
  ldd.chmod(0o755)
  with patch.dict(os.environ,PATH=str(self.base)+':'+os.environ['PATH']):
   result=self.run_package()
  self.assertNotEqual(result.returncode,0)
  self.assertIn('libmissing.so.4 => not found',result.stderr)
 def test_corrupt_qt_payload_stops_before_native_validation(self):
  (self.source/'usr/share/hics/qs/lib/libQt6Core.so.6').write_text('corrupt')
  result=self.run_package();self.assertNotEqual(result.returncode,0);self.assertIn('checksum mismatch',result.stderr);self.assertFalse((self.base/'validated').exists())
 def test_each_missing_administrative_component_stops_packaging(self):
  for name in self.admin_payload:
   with self.subTest(component=name):
    p=self.source/name;data=p.read_bytes();mode=p.stat().st_mode;p.unlink()
    result=self.run_package();self.assertNotEqual(result.returncode,0);self.assertIn(name,result.stderr)
    self.assertFalse((self.base/'validated').exists())
    p.write_bytes(data);p.chmod(mode)
if __name__=='__main__' :unittest.main()
