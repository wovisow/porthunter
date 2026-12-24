use serde::{Deserialize, Serialize};
#[cfg(target_os = "macos")]
use std::time::{SystemTime, UNIX_EPOCH};
use std::{collections::BTreeSet, process::Command};

#[derive(Clone, Debug, Serialize, Deserialize, Ord, PartialOrd, Eq, PartialEq)]
struct Row {
    port: u16,
    pid: i32,
    name: String,
    host: String,
    start: String,
}

#[cfg(target_os = "macos")]
mod platform {
    use super::*;
    extern "C" {
        fn hunter_start(pid: i32) -> u64;
        fn hunter_path(pid: i32, buf: *mut u8, size: u32) -> i32;
    }
    pub const LSOF: &str = "/usr/sbin/lsof";
    pub fn start(pid: i32) -> u64 {
        unsafe { hunter_start(pid) }
    }
    pub fn path(pid: i32) -> Option<String> {
        let mut buf = [0u8; 4096];
        let n = unsafe { hunter_path(pid, buf.as_mut_ptr(), buf.len() as u32) };
        (n > 0).then(|| {
            String::from_utf8_lossy(&buf[..n as usize])
                .trim_end_matches('\0')
                .to_string()
        })
    }
    pub fn reveal(path: String) -> Result<(), String> {
        Command::new("/usr/bin/open")
            .args(["-R", &path])
            .spawn()
            .map(|_| ())
            .map_err(|_| "details".into())
    }
    pub fn signal(row: &Row) -> Result<(), String> {
        verify(row, &scan()?, start(row.pid))?;
        // macOS exposes kill by PID only. Keep the final identity check adjacent.
        if start(row.pid).to_string() != row.start {
            return Err("changed".into());
        }
        if unsafe { libc::kill(row.pid, libc::SIGTERM) } == 0 {
            Ok(())
        } else {
            Err("denied".into())
        }
    }
}

#[cfg(target_os = "linux")]
mod platform {
    use super::*;
    use std::{
        fs,
        os::unix::{
            fs::MetadataExt,
            io::{AsRawFd, FromRawFd, OwnedFd},
        },
    };
    pub const LSOF: &str = "/usr/bin/lsof";
    pub fn start(pid: i32) -> u64 {
        let path = format!("/proc/{pid}");
        if fs::metadata(&path).map(|m| m.uid()).ok() != Some(unsafe { libc::getuid() }) {
            return 0;
        }
        // /proc/PID/stat field 22 counts clock ticks since boot. comm may contain ')'.
        let ticks = fs::read_to_string(format!("{path}/stat"))
            .ok()
            .and_then(|s| {
                s.rsplit_once(')')?
                    .1
                    .split_whitespace()
                    .nth(19)?
                    .parse::<u64>()
                    .ok()
            });
        let hz = unsafe { libc::sysconf(libc::_SC_CLK_TCK) };
        let mut ts = libc::timespec {
            tv_sec: 0,
            tv_nsec: 0,
        };
        if hz <= 0 || unsafe { libc::clock_gettime(libc::CLOCK_BOOTTIME, &mut ts) } != 0 {
            return 0;
        }
        // Reject processes younger than one tick. The initial scan also takes a pre-snapshot.
        ticks
            .filter(|v| {
                *v + 1
                    < (ts.tv_sec as u64 * hz as u64 + ts.tv_nsec as u64 * hz as u64 / 1_000_000_000)
            })
            .unwrap_or(0)
    }
    pub fn path(pid: i32) -> Option<String> {
        fs::read_link(format!("/proc/{pid}/exe"))
            .ok()?
            .into_os_string()
            .into_string()
            .ok()
    }
    pub fn reveal(path: String) -> Result<(), String> {
        let dir = std::path::Path::new(&path).parent().ok_or("details")?;
        Command::new("/usr/bin/xdg-open")
            .arg(dir)
            .spawn()
            .map(|_| ())
            .map_err(|_| "details".into())
    }
    pub fn signal(row: &Row) -> Result<(), String> {
        let fd = unsafe { libc::syscall(libc::SYS_pidfd_open, row.pid, 0) };
        if fd < 0 {
            return Err("verify".into());
        }
        let fd = unsafe { OwnedFd::from_raw_fd(fd as i32) };
        verify(row, &scan()?, start(row.pid))?;
        if unsafe {
            libc::syscall(
                libc::SYS_pidfd_send_signal,
                fd.as_raw_fd(),
                libc::SIGTERM,
                std::ptr::null::<libc::siginfo_t>(),
                0,
            )
        } == 0
        {
            Ok(())
        } else {
            Err("denied".into())
        }
    }
}
fn parse(data: &str) -> Result<Vec<Row>, String> {
    let (mut pid, mut name) = (0, "");
    let mut rows = BTreeSet::new();
    for line in data.lines() {
        if let Some(v) = line.strip_prefix('p') {
            pid = v.parse().map_err(|_| "scan")?;
            name = ""
        } else if let Some(v) = line.strip_prefix('c') {
            name = v
        } else if let Some(v) = line.strip_prefix('n') {
            let (host, num) = v.rsplit_once(':').ok_or("scan")?;
            let port = num.parse().map_err(|_| "scan")?;
            if pid <= 0 || host.is_empty() || name.is_empty() {
                return Err("scan".into());
            }
            rows.insert(Row {
                pid,
                port,
                host: host.into(),
                name: name.into(),
                start: String::new(),
            });
        }
    }
    Ok(rows.into_iter().collect())
}
fn scan() -> Result<Vec<Row>, String> {
    #[cfg(target_os = "linux")]
    let before: std::collections::HashMap<i32, u64> = std::fs::read_dir("/proc")
        .map_err(|_| "scan")?
        .flatten()
        .filter_map(|f| f.file_name().to_str()?.parse().ok())
        .map(|pid| (pid, platform::start(pid)))
        .collect();
    #[cfg(target_os = "macos")]
    let cutoff = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_err(|_| "scan")?
        .as_micros() as u64;
    let out = Command::new(platform::LSOF)
        .args(["-nP", "-iTCP", "-sTCP:LISTEN", "-Fpcn"])
        .env("LC_ALL", "C")
        .output()
        .map_err(|_| "scan")?;
    if !out.stderr.is_empty()
        || !(out.status.success() || (out.status.code() == Some(1) && out.stdout.is_empty()))
    {
        return Err("scan".into());
    }
    let mut rows = parse(&String::from_utf8_lossy(&out.stdout))?;
    for r in &mut rows {
        let stamp = platform::start(r.pid);
        #[cfg(target_os = "macos")]
        let valid = stamp < cutoff;
        #[cfg(target_os = "linux")]
        let valid = before.get(&r.pid) == Some(&stamp);
        r.start = if valid { stamp } else { 0 }.to_string();
    }
    Ok(rows)
}
fn verify(row: &Row, rows: &[Row], stamp: u64) -> Result<(), String> {
    if row.pid <= 1
        || row.pid as u32 == std::process::id()
        || row.port == 0
        || stamp == 0
        || row.start != stamp.to_string()
    {
        return Err("verify".into());
    }
    let mut owners = rows
        .iter()
        .filter(|x| x.port == row.port && x.host == row.host);
    if owners.next() != Some(row) || owners.next().is_some() {
        return Err("changed".into());
    }
    Ok(())
}
#[tauri::command]
async fn listeners() -> Result<Vec<Row>, String> {
    scan()
}
#[tauri::command]
async fn stop(row: Row) -> Result<(), String> {
    if row.pid <= 1 || unsafe { libc::geteuid() } == 0 {
        return Err("verify".into());
    }
    platform::signal(&row)
}
#[derive(Serialize)]
struct Details {
    path: Option<String>,
    stats: Vec<String>,
}
fn same(r: &Row) -> bool {
    r.pid > 1 && r.start != "0" && platform::start(r.pid).to_string() == r.start
}
#[tauri::command]
async fn details(row: Row) -> Result<Details, String> {
    if !same(&row) {
        return Err("details".into());
    }
    let path = platform::path(row.pid);
    let out = Command::new("/bin/ps")
        .args(["-p", &row.pid.to_string(), "-o", "pcpu=,rss=,etime=,ppid="])
        .env("LC_ALL", "C")
        .output()
        .map_err(|_| "details")?;
    let stats = String::from_utf8_lossy(&out.stdout)
        .split_whitespace()
        .map(str::to_owned)
        .collect::<Vec<_>>();
    if !same(&row) || stats.len() != 4 {
        return Err("details".into());
    }
    Ok(Details { path, stats })
}
#[tauri::command]
async fn reveal(row: Row) -> Result<(), String> {
    if !same(&row) {
        return Err("details".into());
    }
    let path = platform::path(row.pid).ok_or("details")?;
    if !same(&row) || !path.starts_with('/') {
        return Err("details".into());
    }
    platform::reveal(path)
}
fn main() {
    tauri::Builder::default()
        .invoke_handler(tauri::generate_handler![listeners, details, reveal, stop])
        .run(tauri::generate_context!())
        .expect("Port Hunter");
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn parse_addresses() {
        let r = parse("p10\ncOne\nn*:80\nn*:80\np21\ncTwo\nn[::1]:9090").unwrap();
        assert_eq!(r.len(), 2);
        assert_eq!(r[1].host, "[::1]");
        assert!(parse("n:bad").is_err());
    }
    #[test]
    fn fail_closed() {
        let mut a = parse("p2147483600\ncOne\nn127.0.0.1:80").unwrap().remove(0);
        a.start = "45".into();
        let mut b = a.clone();
        b.pid -= 1;
        assert!(verify(&a, &[a.clone()], 45).is_ok());
        for rows in [vec![], vec![b.clone()], vec![a.clone(), b]] {
            assert!(verify(&a, &rows, 45).is_err())
        }
        for start in [0, 46] {
            assert!(verify(&a, &[a.clone()], start).is_err())
        }
    }
    // Only the explicitly spawned fixture listens. It exits by itself if the test fails.
    #[test]
    #[ignore]
    fn fixture_listener() {
        use std::io::Write;
        let Ok(token) = std::env::var("PORT_HUNTER_TEST_FIXTURE") else {
            return;
        };
        let socket = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        println!("fixture {} {}", token, socket.local_addr().unwrap().port());
        std::io::stdout().flush().unwrap();
        std::thread::sleep(std::time::Duration::from_secs(12));
    }

    #[test]
    fn only_signal_spawned_fixture() {
        use std::io::{BufRead, BufReader};
        use std::os::unix::process::ExitStatusExt;
        use std::process::Stdio;
        let token = std::process::id().to_string();
        let mut child = Command::new(std::env::current_exe().unwrap())
            .args([
                "--exact",
                "tests::fixture_listener",
                "--ignored",
                "--nocapture",
            ])
            .env("PORT_HUNTER_TEST_FIXTURE", &token)
            .stdout(Stdio::piped())
            .spawn()
            .unwrap();
        let port: u16 = BufReader::new(child.stdout.take().unwrap())
            .lines()
            .map_while(Result::ok)
            .find_map(|line| {
                line.split_once(&format!("fixture {token} "))?
                    .1
                    .parse()
                    .ok()
            })
            .unwrap();
        std::thread::sleep(std::time::Duration::from_millis(80));
        let row = scan()
            .unwrap()
            .into_iter()
            .find(|r| r.pid as u32 == child.id() && r.port == port && r.host == "127.0.0.1")
            .unwrap();
        assert!(same(&row));
        let mut stale = row.clone();
        stale.start = "0".into();
        assert!(platform::signal(&stale).is_err());
        assert!(child.try_wait().unwrap().is_none());
        platform::signal(&row).unwrap();
        assert_eq!(child.wait().unwrap().signal(), Some(libc::SIGTERM));
    }

    #[test]
    fn live_read_only() {
        std::thread::sleep(std::time::Duration::from_millis(60));
        let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let port = listener.local_addr().unwrap().port();
        let rows = scan().unwrap();
        assert!(rows
            .iter()
            .any(|r| r.pid as u32 == std::process::id() && r.port == port && r.start != "0"));
    }
}
