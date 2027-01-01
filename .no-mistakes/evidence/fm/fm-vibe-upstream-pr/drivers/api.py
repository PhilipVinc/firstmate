import json, os, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
ROOT=Path.cwd()
LOG=ROOT/'.vibe-validation/api-requests.jsonl'
class Handler(BaseHTTPRequestHandler):
 def log_message(self,*a): pass
 def do_GET(self):
  self.send_response(200); self.end_headers(); self.wfile.write(b'{"data":[]}')
 def do_POST(self):
  data=json.loads(self.rfile.read(int(self.headers.get('Content-Length',0))))
  with LOG.open('a') as f: f.write(json.dumps({'path':self.path,'auth':self.headers.get('Authorization'), 'request':data})+'\n')
  messages=data.get('messages',[])
  users=[m for m in messages if m['role']=='user']
  text=json.dumps(users[-1] if users else {})
  token='VIBE_GUARD_RELAUNCH_OK' if 'VIBE_GUARD_RELAUNCH_OK' in text else ('VIBE_GUARD_STEER_OK' if ('VIBE_GUARD_READY' not in text and ('steer' in text.lower() or 'FM_INJECT' in text)) else 'VIBE_GUARD_READY')
  delta={'role':'assistant','content':token}
  if messages and messages[-1]['role']!='tool' and data.get('tools'):
   tools=data['tools']; tool=next((t['function'] for t in tools if t['function']['name']=='bash'),None)
   if tool:
    command=str(ROOT/'bin/fm-harness.sh')+' > harness.txt'
    # Inbox path is in the synthetic worker's prompt. Only fixture homes are accepted.
    import re
    match=re.search(r"(/[^\s'\"<>]+/state/vibe-live.inbox)",json.dumps(messages))
    if match and '/.vibe-validation/' in match[1]:
     inbox=match[1]; command+=f'; mkdir -p "{inbox}/handled"; mv "{inbox}"/*.msg "{inbox}/handled/" 2>/dev/null || true'
    delta={'role':'assistant','tool_calls':[{'index':0,'id':'lab_call','type':'function','function':{'name':'bash','arguments':json.dumps({'command':command})}}]}
  time.sleep(1)
  try:
   self.send_response(200); self.send_header('Content-Type','text/event-stream' if data.get('stream') else 'application/json'); self.end_headers()
   if data.get('stream'):
    for d,finish in [(delta,None),({},'tool_calls' if 'tool_calls' in delta else 'stop')]:
     chunk={'id':'lab','object':'chat.completion.chunk','created':1,'model':'lab-model','choices':[{'index':0,'delta':d,'finish_reason':finish}], 'usage': {'prompt_tokens':10,'completion_tokens':5,'total_tokens':15} if finish else None}
     self.wfile.write(('data: '+json.dumps(chunk)+'\n\n').encode()); self.wfile.flush()
    self.wfile.write(b'data: [DONE]\n\n'); self.wfile.flush()
   else:
    self.wfile.write(json.dumps({'id':'lab','object':'chat.completion','created':1,'model':'lab-model','choices':[{'index':0,'message':delta,'finish_reason':'stop'}],'usage':{'prompt_tokens':10,'completion_tokens':5,'total_tokens':15}}).encode())
  except (BrokenPipeError, ConnectionResetError): pass
ThreadingHTTPServer(('127.0.0.1',int(os.environ.get('LAB_API_PORT','18791'))),Handler).serve_forever()
