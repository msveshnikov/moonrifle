// A bad line between the game and the relay, for tools/coop_test.sh: every message waits DELAY ms, LATE % of them another 200-400 ms.
// Order is kept, as on a real TCP line: what comes after a late one waits too.
//   PORT=8092 TO=ws://127.0.0.1:8091 DELAY=75 LATE=5 node tools/coop_proxy.js        75 ms to the relay and 75 back = 150 between players
const { WebSocketServer, WebSocket } = require('ws');
const DELAY = Number(process.env.DELAY || 75), LATE = Number(process.env.LATE || 5) / 100;
let total = 0, late = 0;
function pipe(from, to) {
  let last = 0; // when the message before arrives
  const line = [];
  const next = () => {
    while (line.length && line[0].at <= Date.now()) line.shift().go();
    if (line.length) setTimeout(next, line[0].at - Date.now());
  };
  const put = (at, go) => { last = Math.max(last, at); line.push({ at: last, go }); if (line.length === 1) setTimeout(next, last - Date.now()); };
  from.on('message', (data) => {
    let wait = DELAY; total++;
    if (Math.random() < LATE) { wait += 200 + Math.random() * 200; late++; }
    put(Date.now() + wait, () => { if (to.readyState === WebSocket.OPEN) to.send(data.toString()); });
  });
  // the end of a line comes after everything that was said before it
  from.on('close', (code) => put(Date.now() + DELAY, () => { try { to.close(code >= 1000 && code !== 1005 && code !== 1006 ? code : 1000); } catch { to.terminate(); } }));
}
new WebSocketServer({ port: Number(process.env.PORT || 8092), host: '127.0.0.1' }).on('connection', (a, req) => {
  const b = new WebSocket(process.env.TO + req.url);
  const early = [];
  const hold = (d) => early.push(d);
  a.on('message', hold);
  b.on('open', () => { a.off('message', hold); pipe(a, b); for (const d of early) a.emit('message', d); });
  pipe(b, a);
  a.on('error', () => b.terminate()); b.on('error', () => a.terminate());
});
setInterval(() => { console.log(`${total} messages, ${late} late`); }, 10000);
