"""Optional release-only Finder layout. Only static window settings and positions."""
from pathlib import Path
import sys
from ds_store import DSStore

target = Path(sys.argv[1]) / ".DS_Store"
assert not target.exists()
with DSStore.open(str(target), "w+") as store:
    root = store["."]
    root["vSrn"] = ("long", 1)
    root["vstl"] = ("type", b"icnv")
    root["bwsp"] = dict(ShowStatusBar=False, ShowPathbar=False, ShowToolbar=False,
                        ShowTabView=False, ShowSidebar=False, ContainerShowSidebar=False,
                        WindowBounds="{{220, 190}, {500, 224}}", SidebarWidth=0)
    root["icvp"] = dict(viewOptionsVersion=1, arrangeBy="none", iconSize=112.0,
                        gridSpacing=100.0, gridOffsetX=0.0, gridOffsetY=0.0,
                        textSize=13.0, labelOnBottom=True, showItemInfo=False,
                        showIconPreview=True, backgroundType=0, scrollPositionX=0.0,
                        scrollPositionY=0.0)
    store["DriveCheck.app"]["Iloc"] = (131, 98)
    store["Applications"]["Iloc"] = (369, 98)
with DSStore.open(str(target), "r") as store:
    assert store["DriveCheck.app"]["Iloc"] == (131, 98)
    assert store["Applications"]["Iloc"] == (369, 98)
    assert len(list(store)) == 6
