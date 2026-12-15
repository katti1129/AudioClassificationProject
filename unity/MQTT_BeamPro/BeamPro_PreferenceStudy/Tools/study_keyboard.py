"""PC keyboard console for the Wi-Fi study. Python standard library only."""
import json
import socket
import tkinter as tk
from tkinter import ttk
from concurrent.futures import ThreadPoolExecutor

LABELS = {'side_style':'左右矢印の案内形式','small_cue':'小さい矢印＋文字','central_mesh':'中央の立体矢印','text_turn_arrow':'文字＋小さな回転矢印','format':'表示形式','notice_position':'通知位置','arrow_size':'矢印の大きさ',
          'arrow_position':'矢印の位置','behind_style':'後方の案内方法','Quiet':'静か','Sound':'その他の音','Siren':'サイレン',
          'front':'正面','left':'左','right':'右','behind':'後方','icon_text':'アイコン＋短い文字','icon':'アイコン','text':'文字',
          'upper_left':'左上','upper_right':'右上','lower_center':'下中央','small':'小','medium':'中','large':'大',
          'upper':'高め','center':'中央','lower':'低め','folded_arrow':'折り返し矢印'}

def exchange(host, token, snapshot, action, choice=0):
    request={'token':token,'action':action,'choice':choice,'session':snapshot.get('session',''),'trial':snapshot.get('trial',0)}
    with socket.create_connection((host,19123),timeout=3) as conn:
        conn.settimeout(3)
        conn.sendall((json.dumps(request)+'\n').encode())
        raw=conn.makefile('rb').readline(16384)
        if not raw.endswith(b'\n'): raise ValueError('応答が不完全です')
        return json.loads(raw)

class App:
    def __init__(self,root):
        self.root=root;self.state={};self.future=None;self.held=set();self.pool=ThreadPoolExecutor(max_workers=1)
        root.title('XREAL デザイン比較 — キーボード回答');root.geometry('720x450')
        self.host=tk.StringVar();self.token=tk.StringVar();self.text=tk.StringVar(value='Beam ProのIPと6桁の接続コードを入力してください')
        row=ttk.Frame(root);row.pack(pady=15)
        ttk.Label(row,text='Beam Pro IP').pack(side='left');self.ip=ttk.Entry(row,textvariable=self.host,width=18);self.ip.pack(side='left')
        ttk.Label(row,text='接続コード').pack(side='left');self.code=ttk.Entry(row,textvariable=self.token,width=8);self.code.pack(side='left')
        ttk.Button(row,text='接続 / 状態を取得',command=lambda:self.send('status')).pack(side='left')
        self.panel=ttk.Label(root,textvariable=self.text,justify='left',font=('',15));self.panel.pack(padx=25,pady=20,anchor='w')
        ttk.Label(root,text='1 / 2 / 3：条件を表示　Enter：現在の条件を選択して次へ\n全条件を確認すると回答できます。通信失敗時は「状態を取得」で確認してください。').pack(side='bottom',pady=20)
        root.bind('<KeyPress>',self.press);root.bind('<KeyRelease>',lambda e:self.held.discard(e.keysym))
        root.bind('<FocusOut>',lambda e:self.held.clear());root.after(50,self.poll)
    def press(self,e):
        if self.root.focus_get() in (self.ip,self.code): return
        if e.keysym in self.held:return
        self.held.add(e.keysym)
        if e.char in ('1','2','3'):self.send('select',int(e.char)-1)
        elif e.keysym in ('Return','KP_Enter'):self.send('confirm')
    def send(self,action,choice=0):
        if self.future:return
        if action!='status' and not self.state.get('session'):return
        self.future=self.pool.submit(exchange,self.host.get().strip(),self.token.get().strip(),dict(self.state),action,choice)
    def poll(self):
        if self.future and self.future.done():
            try:
                reply=self.future.result()
                if reply.get('result')=='unauthorized':raise ValueError('接続コードが違います')
                self.state=reply; self.root.focus_set()
                if reply.get('complete'):self.text.set('全15比較が終了しました。回答はBeam Proに保存されています。')
                else:
                    opts=reply.get('options') or []
                    lines=[f"比較 {reply.get('trial',0)+1} / {reply.get('total',15)}",' / '.join(LABELS.get(reply.get(k,''),reply.get(k,'') or '') for k in ('group','state','direction'))]
                    for i,o in enumerate(opts):lines.append(f"{i+1}：{LABELS.get(o,o)} {'←選択中' if i==reply.get('choice') else ''} {'✓確認済み' if reply.get('seen',0)&(1<<i) else ''}")
                    lines.append('Enterで回答できます' if reply.get('canConfirm') else '全条件を表示してください')
                    if reply.get('result')!='ok':lines.append('操作結果：'+reply.get('result',''))
                    self.text.set('\n'.join(lines))
            except Exception as exc:
                self.state={};self.text.set('接続・応答を確認できません。自動再送はしません。\n状態を取得して再開してください。\n'+str(exc))
            self.future=None
        self.root.after(50,self.poll)

if __name__=='__main__':
    root=tk.Tk();App(root);root.mainloop()
