# Derive a variant of a hardcoded pipeline: N slices read and copied in parallel.
import re, sys
src, n, conn, out = sys.argv[1], int(sys.argv[2]), sys.argv[3], sys.argv[4]
s = open(src).read()
hop = re.search(r'    <hop>.*?</hop>\n', s, re.S).group(0)
read, copy = re.findall(r'  <transform>.*?</transform>\n', s, re.S)
read = read.replace('<connection>oracle</connection>', f'<connection>{conn}</connection>')
hops, transforms = '', ''
for i in range(n):
    r = read.replace('<name>read</name>', f'<name>read{i}</name>')
    if n > 1:
        r = r.replace('</sql>', f'\nWHERE MOD(ID, {n}) = {i}</sql>')
    transforms += r + copy.replace('<name>copy</name>', f'<name>copy{i}</name>')
    hops += hop.replace('<from>read<', f'<from>read{i}<').replace('<to>copy<', f'<to>copy{i}<')
s = re.sub(r'<order>.*</order>', lambda m: '<order>\n' + hops + '  </order>', s, flags=re.S)
s = re.sub(r'  <transform>.*</transform>\n', lambda m: transforms, s, flags=re.S)
open(out, 'w').write(s)
