"""One independent, metadata-only census. Invoked under the app's own deny profile."""
import ctypes, hashlib, json, os, stat, sys

lib = ctypes.CDLL(None, use_errno=True)
# Darwin: IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES, process/thread, OFF.
for scope in (0,1):
    if lib.setiopolicy_np(3, scope, 1) != 0 or lib.getiopolicy_np(3,scope) != 1:
        raise SystemExit("No download guard. Comparison refused.")
DATAL = 0x40000000
DIR = os.O_DIRECTORY | os.O_RDONLY | os.O_NONBLOCK | os.O_CLOEXEC | 0x20000000
rows = {}
unseen = 0

def open_folder(parent, name, expected):
    if not stat.S_ISDIR(expected.st_mode) or expected.st_flags & DATAL:
        raise OSError('Not a local directory')
    child = os.open(name, DIR, dir_fd=parent)
    got = os.fstat(child)
    if (got.st_dev,got.st_ino) != (expected.st_dev,expected.st_ino) or got.st_flags&DATAL:
        os.close(child)
        raise OSError('Folder changed')
    return child

def visit(fd, device, prefix, level):
    global unseen
    with os.scandir(fd) as entries:
        for entry in entries:
            if len(rows) > 140_000: raise SystemExit("Select a smaller audit folder")
            if level > 62: raise SystemExit("Depth limit")
            try:
                info=os.stat(entry.name,dir_fd=fd,follow_symlinks=False)
                key=hashlib.sha256(os.fsencode(prefix+entry.name)).hexdigest()
                rows[key]=(info.st_dev,info.st_ino,info.st_size,info.st_blocks*512,
                           bool(info.st_flags&DATAL),info.st_mtime_ns,stat.S_IFMT(info.st_mode))
                if stat.S_ISDIR(info.st_mode) and info.st_dev==device and not info.st_flags&DATAL:
                    child=open_folder(fd,entry.name,info)
                    try: visit(child,device,prefix+entry.name+'/',level+1)
                    finally: os.close(child)
            except OSError: unseen+=1

path=sys.argv[1]
if not path.startswith('/') or any(chunk in ('.','..','') for chunk in path.split('/')[1:]):
    raise SystemExit("Expected absolute directory without symlinks")
fd=os.open('/',DIR)
for chunk in path.split('/')[1:]:
    found=os.stat(chunk,dir_fd=fd,follow_symlinks=False)
    child=open_folder(fd,chunk,found)
    os.close(fd)
    fd=child
visit(fd,os.fstat(fd).st_dev,'',0)
os.close(fd)
print(json.dumps(dict(rows=rows,unseen=unseen),separators=(',',':')))
