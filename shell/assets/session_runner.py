#!/usr/bin/env python3
"""Run one desktop session and clean up its processes on compositor disconnect."""
from __future__ import annotations
import fcntl
import json
import os
from pathlib import Path
from feature_common import unix_endpoint
import re
import select
import selectors
import shutil
import signal
import socket
import subprocess
import sys
import time


def paths():
    signature = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")
    runtime = os.environ.get("XDG_RUNTIME_DIR", "")
    if not runtime or not re.fullmatch(r"[A-Za-z0-9_.-]+", signature):
        raise ValueError("Run Hyprstack in a Hyprland Wayland session")
    return Path(runtime) / ("hics-session-" + signature), Path(runtime) / "hypr" / signature / ".socket2.sock"


def publish_compositor():
    """The desktop job service can survive a compositor crash and a new login."""
    if os.environ.get("HYPRSTACK_NESTED"):
        return
    lock, event = paths()
    if not event.is_socket():
        return
    from theme_manager import atomic_json
    try:
        atomic_json(lock.parent / "hics-compositor.json", {"signature": event.parent.name})
    except OSError as error:
        print("Unable to publish compositor for background jobs:", error, file=sys.stderr)


def activate_plain_shortcuts():
    """Leave basic input available during a crash loop, independent of QML."""
    try:
        subprocess.run(["hyprctl","eval",'if hics_shortcuts and hics_shortcuts.plain then hics_shortcuts.plain("crash") end'],
                       stdin=subprocess.DEVNULL, timeout=2, check=True)
    except (OSError, subprocess.SubprocessError) as error:
        print("hics: fallback shortcuts unavailable:", error, file=sys.stderr)


def stop_child_groups(children, session_disconnected=False):
    """Stop shell leaders on reload; groups belong to the entire login session."""
    for child in reversed(children):
        try:
            if session_disconnected:
                os.killpg(child.pid, signal.SIGTERM)
            elif child.poll() is None:
                child.terminate()
        except ProcessLookupError:
            pass
    deadline = time.monotonic() + 5
    for child in reversed(children):
        try:
            child.wait(timeout=max(.1, deadline - time.monotonic()))
        except subprocess.TimeoutExpired:
            pass
    for child in reversed(children):
        try:
            if session_disconnected:
                os.killpg(child.pid, signal.SIGKILL)
            elif child.poll() is None:
                child.kill()
        except ProcessLookupError:
            pass
        child.wait()


def load_capture_plugin(name="hics-capture"):
    data = Path(os.environ.get("HICS_DATA_DIR", os.environ.get("HYPRSTACK_DATA_DIR", "/usr/share/hics")))
    plugin = data / ("native/" + name + ".so")
    if not plugin.is_file() or not shutil.which("hyprctl"):
        return
    try:
        listed = subprocess.run(["hyprctl", "-j", "plugin", "list"], capture_output=True, text=True, timeout=5, check=True)
        if any(item.get("name") == name for item in json.loads(listed.stdout)):
            return
        result = subprocess.run(["hyprctl", "plugin", "load", str(plugin)], capture_output=True, text=True, timeout=10)
        if result.returncode or result.stdout.strip() != "ok":
            print("Unable to load " + name + ":", result.stdout.strip(), result.stderr.strip(), file=sys.stderr)
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        print("Unable to load " + name + ":", error, file=sys.stderr)


def wait_preflight(child, timeout):
    """Observe exit without reaping the leader until its group is stopped.

    Keeping it waitable reserves the PID/PGID; an unconditional killpg after
    Popen.wait() could otherwise address a reused unrelated process group.
    pidfd readiness wakes immediately, without adding a polling delay.
    """
    descriptor=os.pidfd_open(child.pid)
    try:
        poller=select.poll()
        poller.register(descriptor,select.POLLIN)
        if not poller.poll(max(1,int(timeout*1000))):
            raise subprocess.TimeoutExpired('startup helper',timeout)
        state=os.waitid(os.P_PID,child.pid,os.WEXITED|os.WNOWAIT)
        return state.si_status if state.si_code==os.CLD_EXITED else -state.si_status
    finally:os.close(descriptor)


def report_startup_failure(label, error):
    # Diagnostics must not prevent recovery even when the state disk is full.
    try:
        from launch_issues import save, item, reason
        key = 'xwayland' if label == 'XWayland authorization' else reason(str(error), 'startup')
        detail = f'exit = {error}' if isinstance(error, int) else type(error).__name__
        save([item('hics · '+label, key, detail)])
    except (ImportError,OSError,ValueError,TypeError,KeyError):
        pass


def prepare_session(cancelled=lambda: False):
    """Independent recovery/accessibility jobs overlap palette preparation.

    All jobs finish before QML starts; rollback protection is never deferred.
    Each child has its own deadline and cannot survive a failed preflight.
    """
    from appearance_themes import STATE, session_environment
    # xrdb and XKB need the same endpoint as the authorization job.
    from xwayland_auth import recover_socket
    try:
        recover_socket()
    except OSError as error:
        print("XWayland socket recovery:", error, file=sys.stderr)
    jobs = [("accessibility", "accessibility_manager.py", "startup", 20),
            ("XWayland authorization", "xwayland_auth.py", "startup", 5),
            ("display protection", "display_profiles.py", "status", 20),
            ("configuration recovery", "configuration_manager.py", "status", 20)]
    if STATE.is_file():
        os.environ.update(session_environment())
        jobs.append(("appearance", "appearance_themes.py", "restore", 35))
    pending = []
    try:
        for label, script, operation, timeout in jobs:
            if cancelled():return False
            try:
                child = subprocess.Popen([sys.executable, str(Path(__file__).with_name(script)), operation],
                                         stdout=subprocess.DEVNULL, start_new_session=True)
                pending.append((label, child, time.monotonic() + timeout))
            except OSError as error:
                report_startup_failure(label, error)
                print("Unable to initialize " + label + ":", error, file=sys.stderr)
        from gtk_theme import restore as restore_gtk_theme
        if cancelled():return False
        try:
            restore_gtk_theme()
        except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
            report_startup_failure('GTK', error)
            print("Unable to restore GTK dialog colours:", error, file=sys.stderr)
        for label, child, deadline in pending:
            while True:
                if cancelled():return False
                remaining=deadline-time.monotonic()
                if remaining<=0:
                    report_startup_failure(label, TimeoutError('timeout'))
                    print("Unable to initialize " + label + ": timed out", file=sys.stderr)
                    break
                try:
                    result = wait_preflight(child,min(.25,remaining))
                    if result:
                        report_startup_failure(label, result)
                        print("Unable to initialize " + label + ": exit", result, file=sys.stderr)
                    break
                except subprocess.TimeoutExpired:pass
    finally:
        for _, child, _ in pending:
            # No poll()/wait() has reaped this leader yet, even if it exited.
            # Terminate descendants before releasing its reserved group id.
            try: os.killpg(child.pid, signal.SIGKILL)
            except ProcessLookupError: pass
            child.wait()
    os.environ["QT_QPA_PLATFORMTHEME"] = "hics"
    os.environ["QT_QUICK_CONTROLS_CONF"] = str(Path(os.environ.get("XDG_CONFIG_HOME", Path.home()/".config"))/"hics/qtquickcontrols2.conf")
    return True


def session_wait_timeout(safe_mode, theme_at, capture_at, health_at, now):
    # Recovery mode has no background theme/capture/health jobs. Wake only on
    # compositor events, termination or SIGCHLD, even after days of uptime.
    if safe_mode: return None
    return max(0, min(theme_at, capture_at, health_at if health_at is not None else theme_at) - now)


def run_session(force_safe=False):
    started = time.monotonic()
    lockpath, eventpath = paths()
    children = []
    event = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    unix_endpoint(event.connect,eventpath)
    with lockpath.open("a+") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            event.close()
            return 0
        # A compositor signature lasts for one login across shell restarts.
        os.environ["HICS_FIRST_START"] = "1" if os.fstat(lock.fileno()).st_size == 0 else "0"
        lock.seek(0); lock.truncate()
        lock.write(str(os.getpid())); lock.flush()
        os.chmod(lockpath, 0o600)
        readfd, writefd = os.pipe2(os.O_NONBLOCK | os.O_CLOEXEC)
        previous_fd = signal.set_wakeup_fd(writefd)
        previous = {}
        termination_requested = False
        def handle_signal(signum, frame):
            nonlocal termination_requested
            if signum in (signal.SIGTERM,signal.SIGINT):termination_requested=True
        for sig in (signal.SIGTERM, signal.SIGINT, signal.SIGCHLD):
            previous[sig] = signal.signal(sig, handle_signal)
        result = 0
        transition = 0
        session_disconnected = False
        extensions_started = False
        trial={}
        phase="prepare"
        def trial_result(state):
            if trial:
                try: healing_startup.complete(trial['HICS_CACHE_TRIAL'],state)
                except (OSError,ValueError): pass
        try:
            import shell_recovery
            if force_safe:
                os.environ['HICS_SAFE_MODE']='1'
            try:
                safe_mode = shell_recovery.begin()
            except OSError as error:
                # Recovery must remain reachable with a full/read-only state
                # filesystem. Do not start normal services without crash evidence.
                print('Unable to record shell startup; using recovery:', error, file=sys.stderr)
                safe_mode = True
            from extension_recovery import begin as begin_extensions, finish as finish_extensions
            if not safe_mode:
                try:
                    begin_extensions()
                    extensions_started = True
                except OSError as error:
                    report_startup_failure('extensions', error)
                    print('Unable to record extension startup; using recovery:', error, file=sys.stderr)
                    safe_mode = True
            if safe_mode:
                os.environ['HICS_SAFE_MODE'] = '1'
                os.environ['QT_QPA_PLATFORMTHEME'] = ''
                os.environ['QT_QUICK_CONTROLS_CONF'] = ''
                os.environ['QT_QUICK_CONTROLS_STYLE'] = 'Basic'
                recovery_data=Path(os.environ.get('HICS_DATA_DIR',os.environ.get('HYPRSTACK_DATA_DIR','/usr/share/hics')))
                os.environ['FONTCONFIG_FILE']=str(recovery_data/'shell/recovery/fonts.conf')
            else:
                publish_compositor()
                if prepare_session(lambda:termination_requested) is False:return 0
            if termination_requested:return 0
            try: startup_candidate = None if safe_mode else shell_recovery.candidate()
            except (OSError,ValueError): startup_candidate = None
            print(f"hics startup: preparation {time.monotonic()-started:.3f}s", flush=True)
            # The native shell service owns clipboard capture and its privacy policy.
            # The independent safe entrypoint never loads extensions. Avoid
            # mutating their preferences (or requiring writable storage) here.
            # Read once so a live upgrade cannot relabel an older running session.
            release = ""
            if not safe_mode and not os.environ.get("HYPRSTACK_NESTED"):
                try:
                    marker = Path(__file__).with_name("package-version")
                    release = marker.read_text().strip()
                except OSError:
                    pass
            try:
                import healing_startup
                trial=healing_startup.prepare(safe_mode,shell_recovery.read(shell_recovery.RECORD))
            except (ImportError,OSError,ValueError,TypeError) as error:
                print('Cache trial unavailable:',type(error).__name__,file=sys.stderr)
            shell = subprocess.Popen(["hics-shell"], start_new_session=True, env=dict(os.environ,**trial))
            children.append(shell)
            phase="loading"
            trial_at=None
            with selectors.DefaultSelector() as selector:
                selector.register(event, selectors.EVENT_READ)
                selector.register(readfd, selectors.EVENT_READ)
                done = False
                next_theme_sync = time.monotonic() + (86400 if safe_mode else 30)
                capture_load_at = time.monotonic() + 3
                capture_loaded = safe_mode
                health_at = time.monotonic() + 45 if not safe_mode else None
                while not done:
                    if termination_requested:break
                    if shell.poll() is not None:
                        result = shell.returncode
                        if result not in (0,75,76,-signal.SIGTERM,-signal.SIGINT,-signal.SIGHUP) and not termination_requested:
                            activate_plain_shortcuts()
                        if release and health_at is not None and result not in (0, 75, 76, -signal.SIGTERM, -signal.SIGINT, -signal.SIGHUP):
                            print("hics-health", release, "failed", flush=True)
                        if result in (75,76):
                            transition=result
                            try:record=shell_recovery.read(shell_recovery.RECORD)
                            except (OSError,ValueError):record={}
                            record.update(requested=result==75,active=False,failures=[])
                            from feature_common import atomic_json
                            try:
                                atomic_json(shell_recovery.RECORD,record,private=True)
                            except OSError as error:
                                # The UI has already exited after approving an
                                # unlocked transition. Keep a safe replacement
                                # reachable even if its request cannot persist.
                                print('Unable to persist shell mode; using recovery:',error,file=sys.stderr)
                                transition=75
                            result=0
                        break
                    if health_at is not None and time.monotonic() >= health_at:
                        health_at = None
                        data = Path(os.environ.get('HICS_DATA_DIR', os.environ.get('HYPRSTACK_DATA_DIR','/usr/share/hics')))
                        try:
                            reply = subprocess.run([str(data/'qs/bin/hics-qs'),'ipc','-p',os.environ.get('HICS_SHELL_DIR',os.environ.get('HYPRSTACK_SHELL_DIR',str(data/'shell'))),'call','sessionHealth','ready'],capture_output=True,text=True,timeout=2)
                            if reply.returncode == 0 and reply.stdout.strip() == 'true':
                                phase="ready"
                                trial_result("ready")
                                if trial:
                                    trial_at=time.monotonic()+255
                                if release:
                                    print("hics-health", release, "ready", flush=True)
                                if startup_candidate is not None:
                                    shell_recovery.healthy(startup_candidate,diagnostic=bool(trial))
                        except (OSError,ValueError,subprocess.SubprocessError) as error:
                            report_startup_failure('checkpoint', error)
                            print('Unable to record startup checkpoint:',error,file=sys.stderr)
                        if phase!="ready":
                            phase="unhealthy"
                            trial_result("unhealthy")
                    if trial_at is not None and time.monotonic()>=trial_at:
                        trial_at=None
                        try:
                            reply=subprocess.run([str(data/'qs/bin/hics-qs'),'ipc','-p',
                                os.environ.get('HICS_SHELL_DIR',os.environ.get('HYPRSTACK_SHELL_DIR',str(data/'shell'))),
                                'call','sessionHealth','ready'],capture_output=True,text=True,timeout=2)
                            responsive=reply.returncode==0 and reply.stdout.strip()=='true'
                        except (OSError,ValueError,subprocess.SubprocessError):
                            responsive=False
                        trial_result("stable" if responsive else "unhealthy")
                    if not capture_loaded and time.monotonic() >= capture_load_at:
                        load_capture_plugin()
                        load_capture_plugin("hics-motion")
                        capture_loaded = True
                    if not safe_mode and time.monotonic() >= next_theme_sync:
                        from gtk_theme import sync_new_flatpaks
                        try:
                            sync_new_flatpaks()
                        except (OSError, ValueError, KeyError) as error:
                            print("Unable to sync new Flatpak themes:", error, file=sys.stderr)
                        next_theme_sync = time.monotonic() + 30
                    for key, mask in selector.select(timeout=session_wait_timeout(safe_mode, next_theme_sync, capture_load_at if not capture_loaded else next_theme_sync, health_at if health_at is not None else trial_at, time.monotonic())):
                        if key.fileobj is event:
                            if not event.recv(65536):
                                session_disconnected = True
                                done = True
                        else:
                            signals = os.read(readfd, 4096)
                            if signal.SIGTERM in signals or signal.SIGINT in signals:
                                done = True
        except BaseException:
            result=1
            raise
        finally:
            try:
                stop_child_groups(children, session_disconnected)
                if 'shell_recovery' in locals():
                    if result not in (0,-signal.SIGTERM,-signal.SIGINT,-signal.SIGHUP) and not termination_requested:
                        try:
                            from launch_issues import shell_exit
                            shell_exit(result)
                        except (ImportError,OSError,ValueError,TypeError,KeyError) as error:
                            print('Cannot record shell failure:',error,file=sys.stderr)
                    clean=termination_requested or result in (-signal.SIGTERM,-signal.SIGINT,-signal.SIGHUP)
                    trial_result("crashed" if result and not clean else "interrupted")
                    mode=healing_startup.mode(trial) if trial else 'normal'
                    try: shell_recovery.finish(0 if clean else result,phase=phase,mode=mode)
                    except (OSError,ValueError) as error: print('Unable to record shell exit:',error,file=sys.stderr)
                if extensions_started:
                    try: finish_extensions(0 if clean else result)
                    except (OSError,ValueError) as error: print('Unable to record extension exit:',error,file=sys.stderr)
                if session_disconnected and shutil.which("hics-workspace"):
                    try: subprocess.run(["hics-workspace","cleanup"],timeout=5,check=False)
                    except (OSError,subprocess.SubprocessError) as error: print('Unable to clean workspace session:',error,file=sys.stderr)
            finally:
                # Teardown helpers and disk bookkeeping must never leave the
                # process-wide wakeup FD or signal handlers owned by this run.
                event.close()
                signal.set_wakeup_fd(previous_fd)
                for sig, handler in previous.items():
                    signal.signal(sig, handler)
                os.close(readfd); os.close(writefd)
        return 0 if termination_requested else transition or result


def stop_session(lockpath):
    if not lockpath.exists():
        return
    with lockpath.open("r") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            return
        except BlockingIOError:
            pid = int(lock.read())
            cmdline = Path(f"/proc/{pid}/cmdline").read_bytes()
            if b"session_runner.py" not in cmdline:
                raise ValueError("Unexpected session lock owner")
            os.kill(pid, signal.SIGTERM)
            for _ in range(110):
                try:
                    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                    return
                except BlockingIOError:
                    time.sleep(.05)
            raise ValueError("The previous session has not stopped")


def main():
    action = sys.argv[1] if len(sys.argv) > 1 else "run"
    try:
        if action not in ("run", "start", "stop", "restart"):
            raise ValueError("Use run, start, stop or restart")
        if action == "stop" and not os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
            runtime = os.environ.get("XDG_RUNTIME_DIR")
            if runtime:
                for lockpath in Path(runtime).glob("hics-session-*"):
                    stop_session(lockpath)
            return 0
        lockpath, eventpath = paths()
        if action in ("stop", "restart"):
            stop_session(lockpath)
        if action == "stop": return 0
        if action == "start":
            subprocess.Popen([sys.executable, __file__, "run"], start_new_session=True,
                             stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            return 0
        environment_keys=('HICS_SAFE_MODE','FONTCONFIG_FILE','QT_QUICK_CONTROLS_STYLE',
                          'QT_QPA_PLATFORMTHEME','QT_QUICK_CONTROLS_CONF')
        original_environment={key:os.environ.get(key) for key in environment_keys}
        force_safe=False
        while True:
            result=run_session(force_safe=force_safe)
            if result not in (75,76):return result
            force_safe=result==75
            # begin() reads the committed mode. Do not carry safe-only toolkit
            # environment into a normal startup in this same runner process.
            for key,value in original_environment.items():
                if value is None:os.environ.pop(key,None)
                else:os.environ[key]=value
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        print("hics-session: " + str(error), file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
