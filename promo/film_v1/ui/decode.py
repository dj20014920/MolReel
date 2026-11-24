import sys, base64, os
os.makedirs('out', exist_ok=True); n=0
for line in open(sys.argv[1]):
    if line.startswith('@@IMG '):
        _, name, b = line.strip().split(' ', 2); open(f'out/{name}.png','wb').write(base64.b64decode(b)); n+=1
print('decoded', n)
