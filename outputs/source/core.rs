use std::{process::Command,collections::BTreeSet,ffi::CString,os::raw::c_char};
fn parse(data:&str)->BTreeSet<(u16,u32,String,String)> {
 let(mut pid,mut name)=(0,"");
 let mut rows=BTreeSet::new();
 for line in data.lines(){
 if let Some(v)=line.strip_prefix('p'){pid=v.parse().unwrap_or(0);name=""}
 else if let Some(v)=line.strip_prefix('c'){name=v}
 else if let Some((host,num))=line.strip_prefix('n').and_then(|s|s.rsplit_once(':')){
 if let Ok(port)=num.parse(){if pid>0 {rows.insert((port,pid,name.replace('\t'," "),host.into()));}}
 }}
 rows
}
fn scan()->Option<BTreeSet<(u16,u32,String,String)>>{
 let o=Command::new("/usr/sbin/lsof").args(["-nP","-iTCP","-sTCP:LISTEN","-Fpcn"]).output().ok()?;
 if !o.stderr.is_empty() || !(o.status.success() || (o.status.code()==Some(1)&&o.stdout.is_empty())){return None}
 Some(parse(&String::from_utf8_lossy(&o.stdout)))
}
#[no_mangle] pub extern "C" fn ports()->*mut c_char{
 // A PID born during the scan cannot safely be associated with its output.
 let cutoff = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH)
     .map_or(0, |d| d.as_micros() as u64);
 let Some(rows)=scan() else{return std::ptr::null_mut()};
 CString::new(rows.into_iter().map(|(p,id,n,h)| {
     let start = unsafe { hunter_start(id as i32) };
     let stamp = if start < cutoff { start } else { 0 };
     format!("{p}\t{id}\t{n}\t{h}\t{stamp}\n")
 }).collect::<String>()).unwrap().into_raw()
}
#[no_mangle] pub unsafe extern "C" fn release_ports(p:*mut c_char){drop(CString::from_raw(p))}
#[test]fn listeners(){let r=parse("p11\ncApp\nn*:80\nn*:80\np22\ncOther\nn[::1]:9000\n");assert_eq!(r.len(),2);assert!(r.contains(&(9000,22,"Other".into(),"[::1]".into())))}

extern "C" {
    fn hunter_start(pid: i32) -> u64;
    fn kill(pid: i32, sig: i32) -> i32;
}

type Rows = BTreeSet<(u16, u32, String, String)>;
struct Target<'a> {
    pid: i32,
    port: u16,
    start: u64,
    name: &'a str,
    host: &'a str,
}

fn checked_stop(t: Target, snapshot: impl FnOnce() -> Option<Rows>,
                identity: impl Fn(i32) -> u64, signal: impl FnOnce(i32,i32) -> i32) -> i32 {
    if t.pid <= 1 || t.port == 0 || t.start == 0 || t.name.is_empty() || t.host.is_empty() {
        return 2;
    }
    let Some(rows) = snapshot() else { return 2 };
    let mut owners = rows.iter().filter(|r| r.0 == t.port && r.3 == t.host);
    if !owners.next().is_some_and(|r| r.1 == t.pid as u32 && r.2 == t.name)
        || owners.next().is_some() { return 1; }
    let current = identity(t.pid);
    if current == 0 { return 2; }
    if current != t.start { return 1; }
    // macOS kill takes a PID, so keep the last identity check adjacent to it.
    if signal(t.pid, 15) == 0 { 0 } else { 3 }
}

// Both strings must remain valid NUL-terminated UTF-8 throughout this call.
#[no_mangle]
pub unsafe extern "C" fn stop_listener(pid:i32, port:u16, start:u64,
                                      name:*const c_char, host:*const c_char) -> i32 {
    use std::ffi::CStr;
    if name.is_null() || host.is_null() { return 2; }
    let Ok(name) = CStr::from_ptr(name).to_str() else { return 2 };
    let Ok(host) = CStr::from_ptr(host).to_str() else { return 2 };
    checked_stop(Target { pid, port, start, name, host }, scan,
                 |id| hunter_start(id), |id, sig| kill(id, sig))
}

#[cfg(test)]
mod stop_tests {
    use super::*;
    fn target() -> Target<'static> {
        Target { pid: 42, port: 80, start: 123, name: "App", host: "*" }
    }
    fn rows() -> Option<Rows> { Some(parse("p42\ncApp\nn*:80")) }
    fn forbidden(_:i32, _:i32) -> i32 { panic!("unexpected signal") }

    #[test]
    fn missing_or_reused_identity() {
        assert_eq!(checked_stop(target(), rows, |_| 0, forbidden), 2);
        assert_eq!(checked_stop(target(), rows, |_| 124, forbidden), 1);
        assert_eq!(checked_stop(Target {start:0,..target()}, rows, |_| 0, forbidden), 2);
        assert_eq!(checked_stop(Target {pid:1,..target()}, rows, |_| 123, forbidden), 2);
    }
    #[test]
    fn failed_or_changed_snapshot() {
        assert_eq!(checked_stop(target(), || None, |_| 123, forbidden), 2);
        for data in ["", "p43\ncApp\nn*:80", "p42\ncOther\nn*:80",
                     "p42\ncApp\nn*:81", "p42\ncApp\nn127.0.0.1:80",
                     "p42\ncApp\nn*:80\np43\ncOther\nn*:80"] {
            assert_eq!(checked_stop(target(), || Some(parse(data)), |_| 123, forbidden), 1);
        }
    }
    #[test]
    fn mock_signal_results() {
        for (rc, expected) in [(0,0),(-1,3)] {
            assert_eq!(checked_stop(target(), rows, |_| 123, |pid,sig| {
                assert_eq!((pid,sig), (42,15)); rc
            }), expected);
        }
    }
}

#[test]
fn own_start_is_available_and_stable() {
    let pid = std::process::id() as i32;
    let first = unsafe { hunter_start(pid) };
    assert!(first > 0);
    assert_eq!(first, unsafe { hunter_start(pid) });
}
