from pathlib import Path
import hashlib, json, os, stat, subprocess, sys, tempfile

app = Path(sys.argv[1]).resolve()
cli = app / 'Contents/MacOS/DriveCheck'
policy = app / 'Contents/Resources/Metadata.sb'
probe = Path(sys.argv[2]).resolve()

def call(*args, code=0, payload=None):
    r = subprocess.run([cli,*args],input=payload, capture_output=True, timeout=12)
    assert r.returncode == code, (args[0],r.returncode,r.stderr[:300])
    if code == 1:
        assert not r.stdout and b'/private/tmp' not in r.stderr
        return
    return json.loads(r.stdout)

def snapshot(root):
    return {str(path.relative_to(root)):(s.st_ino,s.st_mtime_ns,s.st_size,s.st_blocks,s.st_flags)
            for path in root.rglob('*') for s in [path.lstat()]}

with tempfile.TemporaryDirectory(prefix='DriveCheckTests.', dir='/private/tmp') as name:
    base = Path(name)
    root = base / 'sample folder'
    root.mkdir()
    sub = root / 'inside'
    sub.mkdir()
    regular = root / 'sample.txt'
    regular.write_bytes(b'original')
    subprocess.run(['/usr/bin/xattr','-w','com.google.drivefs.item-id#S','fake_id',regular],check=True)
    hardlink = sub / 'hardlink'
    os.link(regular,hardlink)
    os.symlink(root,root / 'link')
    os.symlink(regular,root / 'other-link')
    os.mkfifo(root/'no blocking')
    (sub/'빈文件 🎤\n"name".mov').write_bytes(b'a'*12351)
    (sub/'empty').touch()
    (sub/'.hidden').write_bytes(b'one')
    sparse = root/'sparse'
    with sparse.open('wb') as f: f.truncate(1 << 34)
    (root/'empty folder').mkdir()
    initial = snapshot(root)
    subprocess.run(['/usr/bin/sandbox-exec','-D',f'ROOT={root}','-D',f'CLOUD={root}',
                    '-f',policy,probe,regular,root],check=True,timeout=10)
    result = call('--inventory',root)
    assert result['guarded'] and not result.get('error')
    assert result['directories']==3
    assert len(result['files'])==5
    assert result['omitted']==dict(cloudFolders=0,unavailable=0,links=2,special=1,otherVolumes=0,duplicates=1,limits=0)
    assert result['totalBytes']==(1<<34)+12351+3+8
    expected = sum(v[3]*512 for k,v in initial.items() if stat.S_ISREG((root/k).lstat().st_mode)
                   and k != 'inside/hardlink')
    assert result['totalAllocated']==expected
    assert not any(f.get('driveID') for f in result['files'])
    cleaned = call('--scan',root)
    assert cleaned['files']==5 and cleaned['onlineOnly']==0
    assert not any(z in str(cleaned) for z in ['fake_id', 'sample.txt',str(root)])
    assert call('--scan',root)==cleaned
    assert call('--scan',root/'empty folder')['files']==0
    assert len(call('--browse',root)['folders'])==2
    assert call('--identity',regular)['driveID']=='fake_id'
    for mode,path in [('--identity',root/'other-link'),('--identity',root/'link/sample.txt'),
                      ('--identity',sub),('--scan',regular),('--scan',root/'link'),
                      ('--scan',root/'missing'),('--scan',str(sub)+'/../inside'),
                      ('--scan','/'),('--scan','/etc'),('--delete',root)]:
        call(mode,path,code=1)
    sha = hashlib.sha256(b'original').hexdigest()
    meta = dict(id='fake_id',size='8',sha256Checksum=sha)
    def compare(original, fields, expected):
        payload=json.dumps(dict(original=original,drive=fields)).encode()
        answer=call('--verify',regular,payload=payload,code=0 if expected=='matched' else 2)
        assert answer['comparison']==expected
    compare(sha,meta,'matched')
    compare('0'*64,meta,'different')
    compare(sha,{**meta,'id':'other'},'wrongItem')
    compare(sha,{**meta,'size':'9'},'sizeChanged')
    compare(sha,{**meta,'trashed':True},'noEvidence')
    assert initial==snapshot(root)
    print('Packaged scans, links, sparse files, per-file identity, failure paths and comparison passed')
