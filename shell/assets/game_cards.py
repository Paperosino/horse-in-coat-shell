"""Bounded snapshots for explicitly opened game-bar cards."""
import json
import os
from pathlib import Path
import sys
import time

from hics_cli import xdg_directory


def gallery():
    rows=[]
    for env,kind,folder,extensions in (
        ("HYPRSTACK_SCREENSHOTS_DIR","PICTURES","Screenshots",{".png",".jpg",".jpeg",".webp"}),
        ("HYPRSTACK_RECORDINGS_DIR","VIDEOS","Recordings",{".mp4",".mkv",".webm"})):
        base=Path(os.getenv(env) or xdg_directory(kind)/folder)
        try:
            with os.scandir(base) as entries:
                for i,entry in enumerate(entries):
                    if i>=4096:
                        break
                    if Path(entry.name).suffix.lower() not in extensions:
                        continue
                    try:
                        if entry.is_file(follow_symlinks=False):
                            rows.append((entry.stat().st_mtime_ns,entry.name,Path(entry.path).as_uri()))
                    except OSError:
                        continue
        except FileNotFoundError:
            pass
    return [{"name":name,"url":url} for _,name,url in sorted(rows,reverse=True)[:8]]


def usage(pid):
    try:
        path=Path("/proc")/str(pid)/"stat"
        if path.stat().st_uid!=os.getuid():
            return None
        fields=path.read_text().rsplit(")",1)[1].split()
        return int(fields[19]),int(fields[11])+int(fields[12])
    except (OSError,ValueError,IndexError):
        return None


def tasks(pids):
    before={pid:usage(pid) for pid in pids[:256] if type(pid) is int and pid>1}
    start=time.monotonic()
    time.sleep(0.3)  # CPU sample interval, not a readiness wait
    after={pid:usage(pid) for pid in before}
    ticks=(time.monotonic()-start)*os.sysconf("SC_CLK_TCK")
    rows=[{"pid":pid,"cpu":round(100*(end[1]-before[pid][1])/ticks,1)}
          for pid,end in after.items() if end and before[pid] and before[pid][0]==end[0]]
    return sorted(rows,key=lambda row:row["cpu"],reverse=True)[:5]


if __name__=="__main__":
    try:
        print(json.dumps({"items":gallery() if sys.argv[1]=="gallery" else tasks(json.loads(sys.stdin.read(8192)))}))
    except (OSError,ValueError,TypeError) as error:
        print(json.dumps({"error":str(error)}))
        sys.exit(1)
