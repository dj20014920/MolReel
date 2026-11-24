import glob, os, re, sys
from multiprocessing import Pool
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import redfix
A = "/Users/dj/Desktop/몰릴/ios/App/ReelDim/Assets.xcassets/"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "redall")
SETS = "guideAdd|guideAllow|guideEdit|guideIcon|guideShare|guideSwitch|settingsPath"

def job(src):
    dst = os.path.join(OUT, os.path.basename(src))
    n = redfix.fix(src, dst)
    return os.path.basename(src), n

if __name__ == "__main__":
    todo = [f for f in sorted(glob.glob(A + "*/*.jpg"))
            if re.match(rf"({SETS})_", os.path.basename(f)) and not os.path.exists(os.path.join(OUT, os.path.basename(f)))]
    with Pool(4) as p:
        for name, n in p.imap_unordered(job, todo):
            print(name, n, flush=True)
    print("DONE", len(todo))
