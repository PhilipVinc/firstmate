import json,shutil,subprocess
from pathlib import Path
root=Path.cwd(); src=root/'.vibe-validation/native/sessions/unified'; dest=root/'.vibe-validation/journal-fixture'; dest.mkdir(exist_ok=True)
session=dest/'native-session'; shutil.copytree(next(p.parent for p in src.glob('*/meta.json') if '46e231' in str(p)),session)
work=json.loads((session/'meta.json').read_text())['origin_directory']
def check(label,expected):
 out=subprocess.check_output(['python3','bin/fm-vibe-state.py',str(dest),work],text=True).strip(); print(label,'=>',out,flush=True); assert out==expected
check('Native completed Vibe journal','idle')
seq=max(json.loads(line)['sequence'] for journal in (session/'journal').glob('*.jsonl') for line in journal.read_text().splitlines() if line)
journal=session/'journal/9999999999999999.jsonl'; record={'payload':{'delta':[{'op':'set_envelope','state':{'latestTurn':{'status':'in_progress'}}}]},'sequence':seq+1}
journal.write_text(json.dumps(record)); check('Uncommitted native-format tail refuses idle','unknown')
with journal.open('a') as f:f.write('\n')
check('Committed busy envelope overrides idle checkpoint','busy')
record['sequence']+=1; record['payload']['delta'][0]['state']['latestTurn']['status']='completed'
with journal.open('a') as f:f.write(json.dumps(record)+'\n')
check('Committed completion becomes idle','idle')
ambiguous=dest/'other'; ambiguous.mkdir(); (ambiguous/'meta.json').write_text((session/'meta.json').read_text()); check('Two matching sessions refuse idle','unknown')
