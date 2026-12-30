"""Run on a chosen folder. Don't persist any paths or names. No content reads."""
import hashlib, json, os, stat, subprocess, sys, time
from pathlib import Path

bundle=Path(sys.argv[1]).absolute()/'Contents'
cli=bundle/'MacOS/DriveCheck'
policy=bundle/'Resources/Metadata.sb'
cloud=Path.home()/'Library/CloudStorage'
def command(args):
    output=subprocess.run(args,capture_output=True,timeout=90)
    if output.returncode:
        print('Audit stopped.',output.stderr.decode(errors="replace")[-260:])
        raise SystemExit(1)
    return json.loads(output.stdout)

def snapshot(path):
    return command(['/usr/bin/sandbox-exec','-D','ROOT='+path,'-D','CLOUD='+str(cloud),'-f',policy,
                    sys.executable,'-I','-B',str(Path(__file__).with_name('Observe.py').absolute()),path])

def check(path,index):
    before=snapshot(path)
    initial=before['rows']
    observed=command([cli,'--inventory',path])
    after=snapshot(path)
    actual=after['rows']
    lost=initial.keys()-actual.keys()
    new=actual.keys()-initial.keys()
    common=initial.keys()&actual.keys()
    changed=[k for k in common if actual[k]!=initial[k]]
    added=sum(1 for k in common if actual[k][3]>initial[k][3])
    hydrated=sum(1 for k in common if initial[k][4] and not actual[k][4])
    wanted={k:v[:6] for k,v in initial.items() if v[6]==stat.S_IFREG}
    got={hashlib.sha256(os.fsencode(f['relative'])).hexdigest():
         [f['device'],f['inode'],f['logical'],f['allocated'],f['dataless'],f['modified']*10**9+f['nanos']]
         for f in observed['files']}
    # Only count the first entry of each hard link group, matching DriveCheck.
    unique={tuple(v[:2]):v for v in wanted.values()}
    ok=len(unique)==len(got) and all(wanted.get(k)==v for k,v in got.items())
    data=dict(case=index,guard=observed['guarded'],files=len(got),folders=observed['directories'],
              skipped=observed['omitted'],totalBytes=observed['totalBytes'],localBytes=observed['totalAllocated'],
              zeroCloud=sum(1 for v in got.values() if v[4] and not v[3]),
              partial=sum(1 for v in got.values() if v[4] and v[3]),
              mixedAllocated=sum(v[3] for v in got.values() if v[4] and v[3]),
              atLeast100MiB=sum(1 for v in got.values() if v[2]>=104857600),
              bigLogical=sum(v[2] for v in got.values() if v[2]>=104857600),
              bigLocal=sum(v[3] for v in got.values() if v[2]>=104857600),
              noLongerListed=len(lost),newEntries=len(new),changed=len(changed),moreBlocks=added,
              materialized=hydrated,statMatch=ok,
              totalMatch=(sum(v[2] for v in unique.values())==observed['totalBytes'] and
                          sum(v[3] for v in unique.values())==observed['totalAllocated']),
              readErrors=before['unseen']+after['unseen'])
    print(json.dumps(data),flush=True)
    if not ok or not data['guard'] or not data['totalMatch'] or lost or new or changed or data['readErrors']:
        raise SystemExit(2)
if len(sys.argv)<3: raise SystemExit("Usage: Audit.py APP FOLDER ...")
for i, folder in enumerate(sys.argv[2:],1):check(folder,i)
