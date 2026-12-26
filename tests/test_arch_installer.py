"""Exercise installer commands with fake pacman/makepkg; no host mutations."""
import json,os,shutil,subprocess,tempfile,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
class ArchInstaller(unittest.TestCase):
 def setUp(self):
  self.temp=tempfile.TemporaryDirectory();self.addCleanup(self.temp.cleanup);self.base=Path(self.temp.name);self.bin=self.base/'bin';self.bin.mkdir();self.log=self.base/'log'
  self.env=dict(os.environ,PATH=str(self.bin)+':'+os.environ['PATH'],HICS_INSTALL_TEST_LOG=str(self.log),HICS_INSTALL_FIXTURE=str(self.base))
  tool='''#!/usr/bin/python3
import os,sys,json,shutil
from pathlib import Path
name=Path(sys.argv[0]).name;args=sys.argv[1:];base=Path(os.environ['HICS_INSTALL_FIXTURE'])
with open(os.environ['HICS_INSTALL_TEST_LOG'],'a') as log:log.write(json.dumps([name,*args])+'\\n')
if name=='pacman':
 if args[0]=='-Q':
  if args[1:]==['hic-shell']:
   if (base/'shell-removed').exists():sys.exit(1)
   print('hic-shell 1.1.1-67');raise SystemExit(0)
  if len(args)>1:
   if args[1:]==['hics-hyprland'] and os.environ.get('HICS_TEST_OLD_RELEASE') and not (base/'compositor-installed').exists():
    print('hics-hyprland 0.57.2-5');sys.exit(0)
   # A multi-package query reports only the packages that are present.
   present=[name for name in args[1:] if (name=='hics-hyprland' and (base/'compositor-installed').exists())]
   if not present:sys.exit(1)
   for name in present:print(name+' 0.57.2-6')
   raise SystemExit(0)
  if os.environ.get('HICS_TEST_NO_COMPOSITOR') and not (base/'compositor-installed').exists():sys.exit(1)
 elif args[0]=='-T':
  if 'libsecret' not in args and any(a in ('hyprwayland-scanner','glaze','hyprland-protocols','meson','cmake','xorgproto') for a in args):
   # The compositor's own build tools; already present in this fixture.
   raise SystemExit(0)
  if args[1:]==['hics-hyprland=0.57.2','hics-hyprland>=0.57.2-6']:
   if os.environ.get('HICS_TEST_OLD_RELEASE') and not (base/'compositor-installed').exists():print(args[2]);sys.exit(127)
   if os.environ.get('HICS_TEST_NO_COMPOSITOR') and not (base/'compositor-installed').exists():print(args[1]);sys.exit(127)
  elif not (base/'dependencies-installed').exists():print('rsync\\nlibsecret\\npython-numpy\\npython-onnxruntime');sys.exit(127)
 elif args[0]=='-Sp':print('libsecret 2048')
 elif args[0]=='-S' and '--print' not in args:(base/'dependencies-installed').touch()
 elif args[0]=='-R':(base/'shell-removed').touch()
 elif args[0] in ('-Q','-Qi','-Qu'):pass
 elif args[0]=='-Up':print('hic-shell 123456\\nhyprsunset 1234')
 elif args[0]=='-Qp':print('hics-hyprland 0.57.2-6' if 'hics-hyprland-' in args[-1] else 'hic-shell 1.1.1-67')
 elif args[0]=='-Qqp':print('hic-shell')
 elif args[0]=='-U':
  targets=[arg for arg in args[2:] if not arg.startswith('-')]
  assert all(Path(arg).exists() for arg in targets),args
  if any('hics-hyprland-' in arg for arg in args):(base/'compositor-installed').touch()
  if any('hics-hyprland-' in arg for arg in args):(base/'compositor-installed').touch()
elif name=='sudo':
 if os.environ.get('HICS_INSTALL_DENY_SUDO'):sys.exit(1)
 assert args[0]=='--',args
 if args[1]=='/usr/bin/hics-update-guard':sys.exit(0)
 os.execvp(args[1],args[1:])
elif name=='Hyprland':print(json.dumps({'version':'0.57.2','abiHash':'fixture'}))
elif name=='python3':
 if args[0]=='-c':print('fixture')
 elif args[0]=='-':
  # The version probe reads a heredoc; answer as the compositor check would.
  sys.stdin.read();print('ok')
 else:assert args[0].endswith('distribution/check_headers.py'),args
elif name=='rsync':
 # The real source staging is covered by package tests; avoid copying 400MB.
 pass
elif name=='makepkg':
 _pkg=(Path.cwd()/'PKGBUILD');is_compositor=_pkg.is_file() and 'pkgname=hics-hyprland' in _pkg.read_text()
 target=(Path.cwd()/'hics-hyprland-0.57.2-6-x86_64.pkg.tar.zst' if is_compositor else Path(os.environ['PKGDEST'])/'hic-shell-1.1.1-67-x86_64.pkg.tar.zst')
 if '--packagelist' in args:print(target)
 else:
  assert '-i' not in args and '--install' not in args,args
  # The compositor recipe builds without its dependencies; the shell recipe
  # only builds after the dependency step.
  if not is_compositor:assert (base/'dependencies-installed').exists()
  target.write_text('fixture package');Path(str(target)+'.sig').write_text('signature')
'''
  for name in ('pacman','sudo','Hyprland','python3','rsync','makepkg'):
   path=self.bin/name;path.write_text(tool);path.chmod(0o755)
  # Run a source copy of scripts in a path with spaces. Only installer artifacts
  # may be written to this private repository, never to the real checkout.
  self.repo=self.base/'repo with spaces';(self.repo/'packaging/arch').mkdir(parents=True);(self.repo/'distribution').mkdir();(self.repo/'packaging/arch/hics-hyprland').mkdir(parents=True)
  for relative in ('packaging/arch/review.sh','packaging/arch/build-package.sh','packaging/arch/upgrade-hyprland.sh','packaging/arch/PKGBUILD','packaging/arch/hic-shell.install','packaging/arch/hics-hyprland/PKGBUILD','install.sh'):
   target=self.repo/relative;target.write_bytes((ROOT/relative).read_bytes());target.chmod(0o755)
  # upgrade-hyprland.sh reinstalls the shell it removed; the fixture supplies one.
  (self.repo/'hic-shell-1.1.1-141-x86_64.pkg.tar.zst').write_text('fixture shell')
 def run_script(self,*args,entry='packaging/arch/build-package.sh'):
  result=subprocess.run(['bash',str(self.repo/entry),*args],env=self.env,capture_output=True,text=True,timeout=10)
  commands=[json.loads(line) for line in self.log.read_text().splitlines()] if self.log.exists() else []
  return result,commands
 def test_stage_uses_cpu_when_no_runtime_is_installed(self):
  (self.base/'compositor-installed').touch()
  result,commands=self.run_script('--install')
  self.assertEqual(result.returncode,0,result.stderr)
  for op in ('-Sp','-S'):
   plan=next(c for c in commands if c[:2]==['pacman',op] and 'libsecret' in c)
   self.assertIn('python-onnxruntime-cpu',plan)
   self.assertNotIn('python-onnxruntime',plan)
 def test_source_installs_runtime_and_build_dependencies_before_staging(self):
  result,commands=self.run_script('--install')
  self.assertEqual(result.returncode,0,result.stderr)
  check=next(c for c in commands if c[:2]==['pacman','-T'] and 'libsecret' in c);self.assertIn('libsecret',check);self.assertIn('rsync',check);self.assertIn('hics-hyprland=0.57.2',check)
  self.assertIn('python-onnxruntime',check)
  self.assertIn('python-numpy',check)
  # The shell's own runtime build dependencies are installed separately from
  # the compositor switch's package set.
  # The shell's dependencies must be resolved before its recipe is built, even
  # though staging (a plain source copy) happens first.
  shell_check=max(i for i,c in enumerate(commands) if c[:2]==['pacman','-T'] and 'libsecret' in c)
  shell_build=next(i for i,c in enumerate(commands) if c[0]=='makepkg' and '--cleanbuild' in c)
  self.assertLess(shell_check,shell_build)
  stage=next(c for c in commands if c[0]=='rsync')
  self.assertIn('--exclude=/.research',stage)
  self.assertIn('--exclude=/packaging/arch/hics-hyprland/*.tar.gz',stage)
  self.assertIn('--exclude=/packaging/arch/hics-hyprland/src',stage)
  self.assertIn('--exclude=/packaging/arch/hics-hyprland/pkg',stage)
  built=[c for c in commands if c[0]=='makepkg' and '--packagelist' not in c];self.assertEqual(len(built),2)
  # The composer switch, the restored shell, and the built shell itself.
  upgrades=[c for c in commands if c[:2]==['pacman','-U'] and '--ask=4' not in c];self.assertEqual(len(upgrades),2)
  self.assertEqual(len(upgrades[0]),4);self.assertTrue(upgrades[0][-1].endswith('.pkg.tar.zst'))
  # The last install is the freshly built, signed shell package.
  artifact=Path(upgrades[-1][-1]);self.assertTrue(artifact.exists());self.assertTrue(Path(str(artifact)+'.sig').exists())
  # The shell build itself never runs unattended and nothing forces a sync
  # upgrade; --noconfirm appears only inside the compositor switch, which is a
  # separate, explicitly requested operation.
  self.assertFalse(any('-Sy' in c for c in commands))
  self.assertFalse(any(c[0]=='makepkg' and '--noconfirm' in c for c in commands))
 def test_rebuilds_old_compositor_revision_with_same_abi(self):
  self.env['HICS_TEST_OLD_RELEASE']='1'
  result,commands=self.run_script('--install')
  self.assertEqual(result.returncode,0,result.stderr)
  upgrade=next(c for c in commands if c[:2]==['pacman','-U'])
  self.assertIn('hics-hyprland-0.57.2-6-',upgrade[-1])
  self.assertNotIn('--noconfirm',upgrade)
  self.assertFalse(any(c[:2]==['pacman','-R'] or (c[:2]==['pacman','-S'] and 'hyprland' in c) for c in commands))
 def test_replaces_official_compositor_before_building_shell(self):
  self.env['HICS_TEST_NO_COMPOSITOR']='1'
  result,commands=self.run_script('--install')
  self.assertEqual(result.returncode,0,result.stderr)
  upgrades=[c for c in commands if c[:2]==['pacman','-U']]
  # The compositor switch installs the pinned package, then restores the shell
  # that removal deleted; the shell package itself follows at the end.
  self.assertEqual(len(upgrades),3)
  self.assertIn('hics-hyprland-',upgrades[0][-1])
  self.assertIn('hic-shell-',upgrades[1][-1])
  self.assertIn('.pkg.tar.zst',upgrades[2][-1])
  install=next(c for c in commands if c[:2]==['pacman','-S'] and '--print' not in c)
  self.assertNotIn('hyprland=0.57.2',install)
  # The shell that pins the old compositor is removed before the coordinated
  # library move, and the compositor package goes in after it.
  remove=next(i for i,c in enumerate(commands) if c[0]=='pacman' and '-R' in c)
  libraryMove=next(i for i,c in enumerate(commands) if c[:2]==['pacman','-S'] and '--print' not in c)
  self.assertLess(remove,libraryMove)
  self.assertEqual(commands[remove][-1],'hic-shell')
  for package in ('aquamarine','hyprgraphics','hyprlock','hyprland-guiutils'):
   self.assertIn(package,commands[libraryMove])
 @unittest.skipUnless(shutil.which('makepkg') and shutil.which('rsync'), 'Arch makepkg and rsync required')
 def test_real_makepkg_preserves_staged_sources(self):
  # The mocks above check command ordering; this exercises makepkg's actual
  # --cleanbuild, BUILDDIR and startdir semantics on a disposable tiny package.
  for name in ('makepkg','rsync'):
   (self.bin/name).unlink()
   (self.bin/name).symlink_to(shutil.which(name))
  (self.base/'dependencies-installed').touch()
  # The compositor is already installed here, so only the shell recipe builds.
  (self.base/'compositor-installed').touch()
  (self.repo/'source-sentinel').write_text('staged source survived')
  (self.repo/'packaging/arch/PKGBUILD').write_text("""pkgname=hic-shell
pkgver=1.0
pkgrel=1
pkgdesc='installer staging test'
arch=(x86_64)
license=(MIT)
depends=()
makedepends=()
source=()
options=(!strip !debug)
build() { test -f "$startdir/src/hics/source-sentinel"; }
package() { install -Dm644 "$startdir/src/hics/source-sentinel" "$pkgdir/usr/share/hics/source-sentinel"; }
""")
  result,_=self.run_script('--nodeps','--nocheck','--nosign')
  self.assertEqual(result.returncode,0,result.stdout+result.stderr)
  package=next(self.repo.glob('hic-shell-1.0-1-*.pkg.tar.*'))
  listing=subprocess.check_output(['bsdtar','-tf',str(package)],text=True)
  self.assertIn('usr/share/hics/source-sentinel',listing)
 def test_dry_run_never_installs_or_builds(self):
  result,commands=self.run_script('--dry-run','--install');self.assertEqual(result.returncode,0,result.stderr)
  self.assertEqual([c[:2] for c in commands],[['pacman','-T'],['pacman','-Q'],['pacman','-T'],['pacman','-Sp']]);self.assertIn('2048 bytes',result.stdout);self.assertIn('hics-hyprland',result.stdout)
 def test_build_only_does_not_install_artifact(self):
  # Only meaningful once the pinned compositor is installed: otherwise the
  # build-only run stops and asks for the coordinated switch.
  (self.base/'compositor-installed').touch()
  result,commands=self.run_script();self.assertEqual(result.returncode,0,result.stderr);self.assertFalse(any(c[:2]==['pacman','-U'] for c in commands))
 def test_build_only_without_compositor_does_not_touch_the_system(self):
  self.env['HICS_TEST_NO_COMPOSITOR']='1'
  result,commands=self.run_script()
  self.assertNotEqual(result.returncode,0)
  self.assertIn('upgrade-hyprland.sh',result.stderr)
  self.assertFalse(any(c[:2] in (['pacman','-U'],['pacman','-R']) for c in commands))
 def test_prebuilt_installs_without_build_dependencies(self):
  package=self.base/'binary package.pkg.tar.zst';package.write_text('fixture')
  result,commands=self.run_script('--package',str(package),entry='install.sh');self.assertEqual(result.returncode,0,result.stderr)
  self.assertIn('Dependency archives: 1234 bytes',result.stdout)
  self.assertEqual(commands[1][:2],['pacman','-Up'])
  self.assertEqual(commands[3][0],'sudo');self.assertEqual(commands[4],['pacman','-U','--',str(package)])
 def test_trusted_previous_dry_run_is_read_only(self):
  new=self.base/'new.pkg.tar.zst';new.write_text('new')
  old=self.base/'old.pkg.tar.zst';old.write_text('old')
  result,commands=self.run_script('--package',str(new),'--previous',str(old),'--dry-run',entry='install.sh')
  self.assertEqual(result.returncode,0,result.stderr)
  self.assertIn("Trusted rollback base: hic-shell 1.1.1-67",result.stdout)
  self.assertFalse(any(c[0]=='sudo' for c in commands))
 def test_prebuilt_dry_run_is_read_only(self):
  package=self.base/'binary.pkg.tar.zst';package.touch()
  result,commands=self.run_script('--package',str(package),'--dry-run',entry='install.sh');self.assertEqual(result.returncode,0,result.stderr);self.assertEqual([c[:2] for c in commands],[['pacman','-Qqp'],['pacman','-Up']]);self.assertIn('Dependency archives: 1234 bytes',result.stdout)

 def test_failed_authentication_never_reports_a_successful_install(self):
  (self.base/'dependencies-installed').touch();self.env['HICS_INSTALL_DENY_SUDO']='1'
  result,commands=self.run_script('--install')
  self.assertNotEqual(result.returncode,0);self.assertNotIn('Package installed.',result.stdout)
  self.assertTrue(list(self.repo.glob('hic-shell-*.pkg.tar.zst')),'Built artifact must survive installation failure')
 def test_failed_dependency_install_does_not_start_build(self):
  self.env['HICS_INSTALL_DENY_SUDO']='1'
  result,commands=self.run_script('--install')
  # The compositor is built and switched first; the shell source staging and
  # its own build must not start while the dependency install is refused.
  self.assertNotEqual(result.returncode,0);self.assertFalse(any(c[0]=='rsync' for c in commands))
  self.assertFalse(any(c[0]=='makepkg' and '--packagelist' not in c and '--nocheck' not in c for c in commands))

 def test_compositor_source_size(self):
  self.env['HICS_TEST_NO_COMPOSITOR']='1'
  result,commands=self.run_script('--dry-run')
  self.assertEqual(result.returncode,0,result.stderr)
  self.assertIn('Estimated download: 55860235 bytes',result.stdout)
  self.assertFalse(any(c[0]=='sudo' for c in commands))
