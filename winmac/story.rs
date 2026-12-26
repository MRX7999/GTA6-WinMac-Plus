//! Private, single-launch channel between the macOS panel and this F4 instance.
//! A background worker exchanges small atomic files. Only the elected F4 script
//! thread calls VI Trainer. No sockets, shell, general-purpose RPC or auto-apply.
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::{Mutex, OnceLock};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};
use winmac_hle::trainer as menu;

#[derive(Clone, Copy, PartialEq, Eq)]
#[repr(C)]
struct View {
    cash: i64,
    ready: i32,
    hp: i32,
    cap: i32,
    wanted: i32,
    flags: i32,
    busy: i32,
    text: [u8; 256],
}
const _: () = assert!(std::mem::size_of::<View>() == 288);
impl View {
    const EMPTY: Self = Self {
        cash: -1,
        ready: 0,
        hp: 0,
        cap: 0,
        wanted: 0,
        flags: 0,
        busy: 0,
        text: [0; 256],
    };
    fn message(&self) -> String {
        let n = self
            .text
            .iter()
            .position(|&x| x == 0)
            .unwrap_or(self.text.len());
        String::from_utf8_lossy(&self.text[..n]).replace(['\n', '\r'], " ")
    }
}
#[link(name = "wmplus-story")]
unsafe extern "C" {
    fn story_open(base: usize, bytes: usize) -> i32;
    fn story_frame(present: i32, op: i32, values: *const i32, state: *mut View) -> i32;
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct Request {
    id: u64,
    op: i32,
    args: [i32; 5],
}
fn now_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_millis() as u64
}
fn parse(line: &str, seen: u64) -> Option<Request> {
    if line.len() > 120 {
        return None;
    }
    let mut fields = line.split_ascii_whitespace();
    if fields.next()? != "P1" {
        return None;
    }
    let id = fields.next()?.parse().ok()?;
    if id <= seen {
        return None;
    }
    let op = fields.next()?.parse().ok()?;
    let mut args = [0; 5];
    for x in &mut args {
        *x = fields.next()?.parse().ok()?;
    }
    if fields.next().is_some() {
        return None;
    }
    Some(Request { id, op, args })
}
fn valid(r: Request) -> bool {
    let [v, b, c, d, e] = r.args;
    let unused = [b, c, d, e] == [0; 4];
    let weapon = (0..106).contains(&v);
    let ammo = |n: i32| (1..=9999).contains(&n);
    match r.op {
        1 => unused && (10_000..=10_000_000).contains(&v),
        2 => matches!(v, 0 | 1) && [b, c, d, e].iter().all(|x| (0..=100).contains(x)),
        3 => unused && (0..=100).contains(&v),
        4 => weapon && ammo(b) && [c, d, e] == [0; 3],
        5 => unused && ammo(v),
        6 => unused && weapon,
        8 | 9 | 12 | 16 | 20 => unused && matches!(v, 0 | 1),
        7 | 10 | 11 | 13 | 14 | 21..=24 => r.args == [0; 5],
        // Catalog slot, driver seat, no-key option. No external model hashes
        // or entity addresses. Op 16: current (0) or nearby on foot (1).
        15 => {
            (0..329).contains(&v)
                && matches!(b, 0 | 1)
                && matches!(c, 0 | 1)
                && [d, e] == [0; 2]
        }
        _ => false,
    }
}
struct Shared {
    engine: i32,
    view: View,
    pending: Option<Request>,
    ack: u64,
    rc: i32,
    last: Option<Instant>,
}
impl Shared {
    fn active(&self) -> bool {
        self.engine > 0
            && self.view.ready != 0
            && self.last.is_some_and(|t| t.elapsed().as_secs() < 4)
    }
    fn result(&mut self, id: u64, code: i32) {
        self.ack = id;
        self.rc = code;
        self.pending = None;
    }
    fn enqueue(&mut self, r: Request) {
        if self.pending.is_some() {
            return;
        }
        if r.id.abs_diff(now_ms()) > 8_000 {
            self.result(r.id, 4);
        } else if !valid(r) {
            self.result(r.id, 2);
        } else if !self.active() {
            self.result(r.id, 1);
        } else if self.view.busy != 0 {
            self.result(r.id, 3);
        } else {
            self.pending = Some(r);
        }
    }
    fn payload(&self) -> String {
        let v = self.view;
        format!(
            "P1 {} {} {} {} {} {} {} {} {} {} {}\n{}\n{}\n{}\n",
            self.ack,
            self.rc,
            i32::from(self.active()),
            v.hp,
            v.cap,
            v.wanted,
            v.flags,
            v.busy,
            v.cash,
            i32::from(menu::god()),
            self.engine,
            v.message(),
            menu::npc_status().replace(['\r', '\n'], " "),
            menu::wardrobe_status().replace(['\r', '\n'], " ")
        )
    }
}
static CHANNEL: OnceLock<Mutex<Shared>> = OnceLock::new();

fn session() -> Option<PathBuf> {
    let id = std::env::var("WINMAC_PLUS_SESSION").ok()?;
    if id.len() != 32 || !id.bytes().all(|c| c.is_ascii_hexdigit()) {
        return None;
    }
    let exe = std::env::current_exe().ok()?;
    let root = exe.ancestors().nth(3)?;
    if !root.file_name()?.to_str()?.eq_ignore_ascii_case("target") {
        return None;
    }
    let dir = root.join("plus").join(format!("run-{id}"));
    if !fs::symlink_metadata(&dir).ok()?.is_dir() {
        return None;
    }
    (fs::read_to_string(dir.join("owner")).ok()?.trim() == id).then_some(dir)
}
fn replace(dir: &Path, payload: &str) -> std::io::Result<()> {
    let temp = dir.join("state.tmp");
    fs::write(&temp, payload)?;
    fs::rename(temp, dir.join("state"))
}
fn worker(dir: PathBuf) {
    let Some(ch) = CHANNEL.get() else { return };
    let file = dir.join("request");
    let mut last = String::new();
    let mut written = Instant::now();
    let mut seen = 0;
    loop {
        let input = fs::symlink_metadata(&file)
            .ok()
            .filter(|m| m.is_file() && m.len() <= 120)
            .and_then(|_| fs::read_to_string(&file).ok());
        let req = input.as_deref().and_then(|s| parse(s, seen));
        if input.is_some() {
            let _ = fs::remove_file(&file);
        }
        let payload = {
            let Ok(mut s) = ch.lock() else { break };
            if let Some(r) = req {
                seen = r.id;
                s.enqueue(r);
            }
            if let Some(r) = s.pending
                && r.id.abs_diff(now_ms()) > 8_000
            {
                s.result(r.id, 4);
            }
            s.payload()
        };
        if (payload != last || written.elapsed().as_millis() >= 1500)
            && replace(&dir, &payload).is_ok()
        {
            written = Instant::now();
            last = payload;
        }
        std::thread::sleep(Duration::from_millis(150));
    }
}
pub(super) fn init(base: usize, size: usize) {
    let Some(dir) = session() else {
        super::say("Plus: no local panel session");
        return;
    };
    // SAFETY: WinMac has loaded and validated its own image. This occurs before the first script tick.
    let n = unsafe { story_open(base, size) };
    super::say(&format!(
        "Plus: VI Trainer, result={n}, 106 items, 329 vehicles; embedded F4 mode"
    ));
    if CHANNEL
        .set(Mutex::new(Shared {
            engine: n,
            view: View::EMPTY,
            pending: None,
            ack: 0,
            rc: 0,
            last: None,
        }))
        .is_ok()
    {
        if let Err(e) = std::thread::Builder::new()
            .name("plus-panel".into())
            .spawn(move || worker(dir))
        {
            super::say(&format!("Plus: panel unavailable: {e}"));
        }
    }
}
fn f4(r: Request) {
    match r.op {
        20 if menu::god() != (r.args[0] != 0) => {
            menu::toggle_god();
        }
        21 => menu::request_action(menu::ModAction::SwitchNearbyNpc),
        22 => menu::request_action(menu::ModAction::RestoreOriginalNpc),
        23 => menu::request_clothing(menu::ClothingRequest::CopyNearbyNpcOutfit),
        24 => menu::request_clothing(menu::ClothingRequest::ResetBaseOutfit),
        _ => {}
    }
}
pub(super) fn frame(exists: bool) {
    let Some(ch) = CHANNEL.get() else { return };
    let request = {
        let Ok(mut s) = ch.try_lock() else { return };
        if s.engine <= 0 {
            return;
        }
        if let Some(r) = s.pending {
            if r.id.abs_diff(now_ms()) > 8_000 {
                s.result(r.id, 4);
            } else if !exists || !s.active() {
                s.result(r.id, 1);
            } else if s.view.busy != 0 {
                s.result(r.id, 3);
            }
        }
        s.pending.take()
    };
    let r = request.unwrap_or(Request {
        id: 0,
        op: 0,
        args: [0; 5],
    });
    if r.op >= 20 {
        f4(r);
    }
    let op = if r.op < 20 { r.op } else { 0 };
    let mut v = View::EMPTY;
    // SAFETY: no concurrent story_frame; script thread and C layout are fixed. The five numbers
    // and view remain live until return. No external address or string is accepted from the UI.
    let rc = unsafe { story_frame(i32::from(exists), op, r.args.as_ptr(), &mut v) };
    let Ok(mut s) = ch.lock() else { return };
    if let Some(req) = request {
        s.result(req.id, rc);
        super::say(&format!("Plus: action {} dispatched, rc={rc}", req.op));
    }
    if rc < 0 {
        s.engine = rc;
        super::say(&format!("Plus: disabled by runtime, code={rc}"));
    }
    if v.ready == 1 && s.view.ready == 0 {
        super::say("Plus: character ready");
    }
    s.last = Some(Instant::now());
    s.view = v;
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn story_channel_rejects_replay_and_malformed_commands() {
        let line = "P1 107 1 10000 0 0 0 0";
        assert!(parse(line, 107).is_none());
        assert!(parse("P1 109 2 0 1 2 3 4 unexpected", 0).is_none());
        assert!(parse("P2 109 7 0 0 0 0 0", 0).is_none());
        let r = parse(line, 0).unwrap();
        assert!(valid(r));
        for (op, args) in [
            (1, [9_999, 0, 0, 0, 0]),
            (1, [10_000_001, 0, 0, 0, 0]),
            (2, [2, 1, 2, 3, 4]),
            (2, [1, 101, 100, 100, 1]),
            (3, [-1, 0, 0, 0, 0]),
            (4, [106, 100, 0, 0, 0]),
            (6, [-1, 0, 0, 0, 0]),
            (8, [2, 0, 0, 0, 0]),
            (15, [-1, 0, 1, 0, 0]),
            (15, [329, 1, 1, 0, 0]),
            (15, [328, 2, 0, 0, 0]),
            (15, [0, 0, -1, 0, 0]),
            (15, [0, 1, 1, 1, 0]),
            (15, [0, 1, 1, 0, 1]),
            (16, [2, 0, 0, 0, 0]),
            (16, [0, 1, 0, 0, 0]),
            (17, [0; 5]),
            (0, [0; 5]),
            (25, [0; 5]),
        ] {
            assert!(!valid(Request { op, args, ..r }));
        }
    }
    #[test]
    fn story_all_allowed_actions_are_bounded() {
        for op in (1..=16).chain(20..=24) {
            let args = match op {
                1 => [10_000_000, 0, 0, 0, 0],
                2 => [1, 100, 0, 30, 50],
                3 => [100, 0, 0, 0, 0],
                4 => [105, 9999, 0, 0, 0],
                5 => [1, 0, 0, 0, 0],
                6 => [77, 0, 0, 0, 0],
                8 | 9 | 12 | 16 | 20 => [1, 0, 0, 0, 0],
                15 => [328, 1, 1, 0, 0],
                _ => [0; 5],
            };
            assert!(valid(Request { id: 1, op, args }));
        }
    }
    #[test]
    fn story_all_vehicle_combinations_round_trip() {
        for n in 0..329 {
            for seat in 0..=1 {
                for keys in 0..=1 {
                    let line = format!("P1 88 15 {n} {seat} {keys} 0 0");
                    let r = parse(&line, 87).unwrap();
                    assert!(valid(r));
                    assert_eq!(r.args, [n, seat, keys, 0, 0]);
                    assert!(parse(&line, 88).is_none());
                }
            }
        }
        for v in 0..=1 {
            assert!(valid(Request { id: 1, op: 16, args: [v, 0, 0, 0, 0] }));
        }
    }
    #[test]
    fn story_never_queues_at_boot_while_busy_or_after_timeout() {
        let mut s = Shared {
            engine: 1,
            view: View::EMPTY,
            pending: None,
            ack: 0,
            rc: 0,
            last: None,
        };
        let r = Request {
            id: now_ms(),
            op: 1,
            args: [10_000, 0, 0, 0, 0],
        };
        s.enqueue(r);
        assert!(s.pending.is_none() && s.rc == 1);
        s.last = Some(Instant::now());
        s.view.ready = 1;
        s.view.busy = 2;
        s.enqueue(r);
        assert!(s.pending.is_none() && s.rc == 3);
        s.view.busy = 0;
        s.enqueue(Request { id: 1, ..r });
        assert!(s.pending.is_none() && s.rc == 4);
        s.enqueue(r);
        assert_eq!(s.pending, Some(r));
        assert!(s.payload().starts_with("P1 1 4 1 "));
    }
}
