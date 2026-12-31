//! HTTP for the core.
//!
//! Extism has its own HTTP function, but it opens a new connection for every
//! request. The TLS setup made each call several times slower. This one keeps
//! connections open and shares them between all clients. That is safe because
//! the core signs in with headers on each request, not through the connection.

use std::cell::Cell;
use std::sync::OnceLock;
use std::time::{Duration, Instant};

use extism::{CurrentPlugin, Error, UserData, Val};
use extism_manifest::HttpRequest;
use ureq::{
    http::{header::LOCATION, Request, Uri},
    Agent,
};

/// The core may only contact these domains and their subdomains.
const ALLOWED_DOMAINS: [&str; 3] = ["1password.com", "1password.ca", "1password.eu"];

/// 1Password keeps saved files here, and redirects downloads to it. The core may
/// not contact these directly. See https://support.1password.com/ports-domains/.
const FILE_DOMAINS: [&str; 3] = [
    "1passwordusercontent.com",
    "1passwordusercontent.ca",
    "1passwordusercontent.eu",
];

const MAX_REDIRECTS: usize = 3;

const MAX_RESPONSE_BYTES: u64 = 50 * 1024 * 1024;

thread_local! {
    /// Status of the last response. The core asks for it in a second call. Both
    /// calls happen within one run of the core, which stays on one thread.
    static LAST_STATUS: Cell<u16> = const { Cell::new(0) };
}

fn agent() -> &'static Agent {
    static AGENT: OnceLock<Agent> = OnceLock::new();
    AGENT.get_or_init(|| build_agent(true))
}

fn build_agent(https_only: bool) -> Agent {
    Agent::config_builder()
        .https_only(https_only)
        .http_status_as_error(false)
        // We follow redirects ourselves, to check each host. See `send`.
        .max_redirects(0)
        .build()
        .new_agent()
}

fn is_allowed(host: &str, redirected: bool) -> bool {
    let host = host.to_ascii_lowercase();
    let within = |domain: &&str| {
        host.strip_suffix(domain)
            .is_some_and(|rest| rest.ends_with('.'))
    };
    ALLOWED_DOMAINS.iter().any(within) || (redirected && FILE_DOMAINS.iter().any(within))
}

struct Reply {
    status: u16,
    /// The full address in the `Location` header, if there is one.
    location: Option<Uri>,
    body: Vec<u8>,
}

/// Sends a request, and follows redirects if it only reads and has no body.
fn send(
    agent: &Agent,
    is_allowed: fn(&str, bool) -> bool,
    request: &HttpRequest,
    body: Option<&[u8]>,
    timeout: Option<Duration>,
) -> Result<(u16, Vec<u8>), Error> {
    let start = Instant::now();
    let mut request = request.clone();
    let method = request.method.as_deref().unwrap_or("GET");
    let may_redirect = method.eq_ignore_ascii_case("GET") && body.is_none();

    for count in 0..=MAX_REDIRECTS {
        let time_left = timeout.map(|limit| limit.saturating_sub(start.elapsed()));
        let reply = send_once(agent, is_allowed, &request, body, time_left, count > 0)?;

        let target = match reply.location {
            Some(target) if may_redirect && matches!(reply.status, 301 | 302 | 303 | 307 | 308) => {
                target
            }
            _ => return Ok((reply.status, reply.body)),
        };

        // The headers sign us in, so only the server they were meant for gets them.
        let current: Uri = request.url.parse()?;
        if (current.scheme(), current.authority()) != (target.scheme(), target.authority()) {
            request.headers.clear();
        }
        request.url = target.to_string();
    }
    Err(Error::msg("too many HTTP redirects"))
}

fn send_once(
    agent: &Agent,
    is_allowed: fn(&str, bool) -> bool,
    request: &HttpRequest,
    body: Option<&[u8]>,
    timeout: Option<Duration>,
    redirected: bool,
) -> Result<Reply, Error> {
    if timeout == Some(Duration::ZERO) {
        return Err(Error::msg("timeout"));
    }

    let method = request.method.as_deref().unwrap_or("GET").to_uppercase();
    let mut builder = Request::builder().method(method.as_str()).uri(&request.url);
    for (name, value) in &request.headers {
        builder = builder.header(name, value);
    }

    // Check the parsed address, so that we check the same host that ureq uses.
    let host = builder
        .uri_ref()
        .and_then(|uri| uri.host())
        .ok_or_else(|| Error::msg("the HTTP request has no valid address"))?;
    if !is_allowed(host, redirected) {
        return Err(Error::msg(format!(
            "HTTP requests to {host} are not allowed"
        )));
    }

    let host = host.to_string();
    let failed = |error: ureq::Error| connection_error(&host, &error);

    let response = match body {
        Some(bytes) => {
            let request = agent.configure_request(builder.body(bytes)?);
            agent.run(request.timeout_global(timeout).build())
        }
        None => {
            let request = agent.configure_request(builder.body(())?);
            agent.run(request.timeout_global(timeout).build())
        }
    }
    .map_err(failed)?;

    let status = response.status().as_u16();
    let location = response
        .headers()
        .get(LOCATION)
        .and_then(|value| value.to_str().ok()?.parse::<Uri>().ok())
        .filter(|uri| uri.host().is_some());
    let body = response
        .into_body()
        .into_with_config()
        .limit(MAX_RESPONSE_BYTES)
        .read_to_vec()
        .map_err(failed)?;
    Ok(Reply {
        status,
        location,
        body,
    })
}

/// Uses the same JSON form as errors from the core, so Elixir can give it a type.
fn connection_error(host: &str, error: &ureq::Error) -> Error {
    let message = format!("could not get a response from {host}: {error}");
    Error::msg(serde_json::json!({ "name": "ConnectionFailed", "message": message }).to_string())
}

/// Takes the place of `http_request` in Extism.
pub fn http_request(
    plugin: &mut CurrentPlugin,
    inputs: &[Val],
    outputs: &mut [Val],
    _data: UserData<()>,
) -> Result<(), Error> {
    LAST_STATUS.set(0);

    let request = take_bytes(plugin, &inputs[0])?
        .ok_or_else(|| Error::msg("http_request: the request is missing"))?;
    let request: HttpRequest = serde_json::from_slice(&request)?;
    let body = take_bytes(plugin, &inputs[1])?;

    let (status, bytes) = send(
        agent(),
        is_allowed,
        &request,
        body.as_deref(),
        plugin.time_remaining(),
    )?;

    LAST_STATUS.set(status);
    let handle = plugin.memory_new(&bytes)?;
    outputs[0] = Val::I64(handle.offset() as i64);
    Ok(())
}

/// Takes the place of `http_status_code` in Extism.
pub fn http_status_code(
    _plugin: &mut CurrentPlugin,
    _inputs: &[Val],
    outputs: &mut [Val],
    _data: UserData<()>,
) -> Result<(), Error> {
    outputs[0] = Val::I32(LAST_STATUS.get().into());
    Ok(())
}

/// Copies a block out of the core's memory, then frees it. Offset 0 means none.
fn take_bytes(plugin: &mut CurrentPlugin, offset: &Val) -> Result<Option<Vec<u8>>, Error> {
    let offset = offset
        .i64()
        .ok_or_else(|| Error::msg("http_request: expected an i64 offset"))?;
    if offset == 0 {
        return Ok(None);
    }
    let handle = plugin
        .memory_handle(offset as u64)
        .ok_or_else(|| Error::msg("http_request: bad memory offset"))?;
    let bytes = plugin.memory_bytes(handle)?.to_vec();
    plugin.memory_free(handle)?;
    Ok(Some(bytes))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::{BufRead, BufReader, Read, Write};
    use std::net::TcpListener;
    use std::sync::{Arc, Mutex};

    /// Request lines and headers, one entry per connection.
    type Log = Arc<Mutex<Vec<Vec<String>>>>;

    /// A small HTTP server. It closes each connection after `per_connection`
    /// requests, without saying so first.
    fn serve(response: &'static str, per_connection: usize, delay: Duration) -> (String, Log) {
        let listener = TcpListener::bind("127.0.0.1:0").unwrap();
        let url = format!("http://{}/", listener.local_addr().unwrap());
        let log: Log = Arc::default();
        let shared = log.clone();
        std::thread::spawn(move || {
            for stream in listener.incoming() {
                let mut stream = stream.unwrap();
                let index = {
                    let mut log = shared.lock().unwrap();
                    log.push(vec![]);
                    log.len() - 1
                };
                let shared = shared.clone();
                std::thread::spawn(move || {
                    let mut reader = BufReader::new(stream.try_clone().unwrap());
                    for _ in 0..per_connection {
                        let mut head = String::new();
                        while !head.ends_with("\r\n\r\n") {
                            if reader.read_line(&mut head).unwrap_or(0) == 0 {
                                return;
                            }
                        }
                        let length = head
                            .to_lowercase()
                            .lines()
                            .find_map(|l| l.strip_prefix("content-length: ")?.parse().ok())
                            .unwrap_or(0);
                        let mut body = vec![0; length];
                        reader.read_exact(&mut body).unwrap();
                        head.push_str(&String::from_utf8(body).unwrap());
                        shared.lock().unwrap()[index].push(head);
                        std::thread::sleep(delay);
                        stream.write_all(response.as_bytes()).unwrap();
                    }
                });
            }
        });
        (url, log)
    }

    const OK: &str = "HTTP/1.1 200 OK\r\nContent-Length: 2\r\nSet-Cookie: id=1\r\n\r\nhi";
    const SECOND: Option<Duration> = Some(Duration::from_secs(1));

    fn any_host(_host: &str, _redirected: bool) -> bool {
        true
    }

    #[test]
    fn allows_only_1password_hosts() {
        for host in ["my.1password.com", "a.b.1password.eu", "MY.1Password.CA"] {
            assert!(is_allowed(host, false), "{host}");
        }
        for host in [
            "1password.com",
            "evil1password.com",
            "my.1password.com.evil.test",
            "my.1password.com.",
            "example.com",
            "127.0.0.1",
            "",
        ] {
            assert!(!is_allowed(host, false), "{host}");
            assert!(!is_allowed(host, true), "{host}");
        }
        for host in ["f.1passwordusercontent.com", "f.1PasswordUserContent.eu"] {
            assert!(!is_allowed(host, false), "{host}");
            assert!(is_allowed(host, true), "{host}");
        }
        for host in ["1passwordusercontent.com", "x.evil1passwordusercontent.com"] {
            assert!(!is_allowed(host, true), "{host}");
        }
    }

    #[test]
    fn blocked_hosts_get_no_request() {
        let (url, log) = serve(OK, 9, Duration::ZERO);
        let error = send(
            &build_agent(false),
            is_allowed,
            &HttpRequest::new(url),
            None,
            SECOND,
        )
        .unwrap_err();
        assert!(error.to_string().contains("not allowed"), "{error}");

        // The text before `@` is a user name, not a host.
        let tricky = HttpRequest::new("https://my.1password.com@127.0.0.1/");
        assert!(send(agent(), is_allowed, &tricky, None, SECOND).is_err());
        assert!(log.lock().unwrap().is_empty());
    }

    #[test]
    fn refuses_plain_http() {
        let request = HttpRequest::new("http://my.1password.com/");
        let error = send(agent(), is_allowed, &request, None, SECOND).unwrap_err();
        assert!(error.to_string().contains("https"), "{error}");
    }

    #[test]
    fn reuses_the_connection_and_keeps_no_cookies() {
        let (url, log) = serve(OK, 9, Duration::ZERO);
        let agent = build_agent(false);
        let mut request = HttpRequest::new(url);
        request.method = Some("post".into());
        request.headers.insert("X-Test".into(), "yes".into());

        for _ in 0..3 {
            let (status, body) = send(&agent, any_host, &request, Some(b"ping"), SECOND).unwrap();
            assert_eq!((status, body.as_slice()), (200, b"hi".as_slice()));
        }

        let log = log.lock().unwrap();
        assert_eq!(log.len(), 1, "expected one connection");
        assert_eq!(log[0].len(), 3);
        for request in &log[0] {
            assert!(request.starts_with("POST / HTTP/1.1"), "{request}");
            assert!(request.to_lowercase().contains("x-test: yes"), "{request}");
            assert!(request.ends_with("ping"), "{request}");
            assert!(!request.to_lowercase().contains("cookie"), "{request}");
        }
    }

    #[test]
    fn recovers_when_the_server_closed_the_connection() {
        let (url, log) = serve(OK, 1, Duration::ZERO);
        let agent = build_agent(false);
        for _ in 0..3 {
            let request = HttpRequest::new(&url);
            assert_eq!(
                send(&agent, any_host, &request, None, SECOND).unwrap().0,
                200
            );
            std::thread::sleep(Duration::from_millis(50));
        }
        assert_eq!(log.lock().unwrap().len(), 3);
    }

    fn redirect_to(target: &str) -> &'static str {
        format!("HTTP/1.1 302 Found\r\nLocation: {target}\r\nContent-Length: 0\r\n\r\n").leak()
    }

    fn signed_in(url: &str) -> HttpRequest {
        let mut request = HttpRequest::new(url);
        request.headers.insert("X-Session".into(), "private".into());
        request
    }

    #[test]
    fn returns_error_statuses() {
        let (url, _) = serve(
            "HTTP/1.1 429 Slow\r\nContent-Length: 0\r\n\r\n",
            9,
            Duration::ZERO,
        );
        let request = HttpRequest::new(url);
        let (status, _) = send(&build_agent(false), any_host, &request, None, SECOND).unwrap();
        assert_eq!(status, 429);
    }

    #[test]
    fn follows_a_download_to_another_host_without_the_headers() {
        let (target, target_log) = serve(OK, 9, Duration::ZERO);
        let (url, log) = serve(
            redirect_to(&format!("{target}file?sig=a%2Fb")),
            9,
            Duration::ZERO,
        );

        let reply = send(
            &build_agent(false),
            any_host,
            &signed_in(&url),
            None,
            SECOND,
        )
        .unwrap();
        assert_eq!(reply, (200, b"hi".to_vec()));

        assert!(log.lock().unwrap()[0][0].contains("private"));
        let request = &target_log.lock().unwrap()[0][0];
        assert!(request.starts_with("GET /file?sig=a%2Fb "), "{request}");
        assert!(!request.contains("private"), "{request}");
    }

    #[test]
    fn does_not_follow_a_redirect_to_a_host_that_is_not_allowed() {
        fn only_first(_host: &str, redirected: bool) -> bool {
            !redirected
        }
        let (target, target_log) = serve(OK, 9, Duration::ZERO);
        let (url, _) = serve(redirect_to(&target), 9, Duration::ZERO);
        let request = signed_in(&url);
        let error = send(&build_agent(false), only_first, &request, None, SECOND).unwrap_err();
        assert!(error.to_string().contains("not allowed"), "{error}");
        assert!(target_log.lock().unwrap().is_empty());
    }

    #[test]
    fn does_not_send_a_change_or_a_body_to_another_address() {
        let (target, target_log) = serve(OK, 9, Duration::ZERO);
        let (url, _) = serve(redirect_to(&target), 9, Duration::ZERO);
        for (method, body) in [("POST", Some(&b"x"[..])), ("DELETE", None)] {
            let mut request = signed_in(&url);
            request.method = Some(method.into());
            let (status, _) = send(&build_agent(false), any_host, &request, body, SECOND).unwrap();
            assert_eq!(status, 302);
        }
        assert!(target_log.lock().unwrap().is_empty());
    }

    #[test]
    fn stops_after_a_few_redirects() {
        // Each server sends us to the one before it.
        let (mut url, last_log) = serve(OK, 9, Duration::ZERO);
        for _ in 0..=MAX_REDIRECTS {
            url = serve(redirect_to(&url), 9, Duration::ZERO).0;
        }
        let request = HttpRequest::new(url);
        let error = send(&build_agent(false), any_host, &request, None, SECOND).unwrap_err();
        assert!(error.to_string().contains("too many"), "{error}");
        assert!(last_log.lock().unwrap().is_empty());
    }

    #[test]
    fn says_why_a_connection_failed() {
        // Bind to get a free port, then close it again.
        let address = TcpListener::bind("127.0.0.1:0")
            .unwrap()
            .local_addr()
            .unwrap();
        let request = HttpRequest::new(format!("http://{address}/"));
        let error = send(&build_agent(false), any_host, &request, None, SECOND).unwrap_err();
        let error: serde_json::Value = serde_json::from_str(&error.to_string()).unwrap();
        assert_eq!(error["name"], "ConnectionFailed");
        let message = error["message"].as_str().unwrap();
        assert!(message.contains("127.0.0.1"), "{message}");
        assert!(message.contains("refused"), "{message}");
    }

    #[test]
    fn stops_at_the_timeout() {
        let (url, _) = serve(OK, 9, Duration::from_secs(5));
        let start = Instant::now();
        let request = HttpRequest::new(url);
        let timeout = Some(Duration::from_millis(100));
        assert!(send(&build_agent(false), any_host, &request, None, timeout).is_err());
        assert!(start.elapsed() < Duration::from_secs(2));
        assert!(send(
            &build_agent(false),
            any_host,
            &request,
            None,
            Some(Duration::ZERO)
        )
        .is_err());
    }

    #[test]
    fn refuses_a_response_that_is_too_big() {
        let head = format!(
            "HTTP/1.1 200 OK\r\nContent-Length: {}\r\n\r\n",
            MAX_RESPONSE_BYTES + 1
        );
        let response = head + &"x".repeat(MAX_RESPONSE_BYTES as usize + 1);
        let (url, _) = serve(response.leak(), 9, Duration::ZERO);
        let request = HttpRequest::new(url);
        let timeout = Some(Duration::from_secs(20));
        let error = send(&build_agent(false), any_host, &request, None, timeout).unwrap_err();
        assert!(error.to_string().contains("limit"), "{error}");
    }

    /// Shows the gain on a real connection. Sends no account data. Run with:
    /// `cargo test -- --ignored --nocapture`
    #[test]
    #[ignore = "uses the network"]
    fn times_real_requests() {
        for _ in 0..4 {
            let start = Instant::now();
            let request = HttpRequest::new("https://my.1password.com/");
            let (status, _) = send(
                agent(),
                is_allowed,
                &request,
                None,
                Some(Duration::from_secs(20)),
            )
            .unwrap();
            println!("status {status} in {:?}", start.elapsed());
        }
    }
}
