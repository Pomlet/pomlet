//! WebAuthn origin and relying-party ID checks.

/// A secure document origin: `https://host[:port]`.
#[derive(Debug, PartialEq, Eq)]
pub struct Origin {
    pub serialized: String,
    pub host: String,
}

impl Origin {
    pub fn of(uri: &str) -> Option<Origin> {
        let uri = glib::Uri::parse(uri, glib::UriFlags::NONE).ok()?;
        if !uri.scheme().eq_ignore_ascii_case("https") {
            return None;
        }
        let host = uri.host()?.to_ascii_lowercase();
        // Relying parties are domains; IP literals cannot own credentials.
        if host.is_empty() || host.contains(':') || host.parse::<std::net::Ipv4Addr>().is_ok() {
            return None;
        }
        let serialized = match uri.port() {
            -1 | 443 => format!("https://{host}"),
            port => format!("https://{host}:{port}"),
        };
        Some(Origin { serialized, host })
    }

    /// The RP ID must be the host or a parent domain that is no public suffix.
    pub fn permits(&self, rp_id: &str) -> bool {
        let valid = !rp_id.is_empty()
            && !rp_id.ends_with('.')
            && rp_id.bytes().all(|byte| byte.is_ascii_lowercase() || byte.is_ascii_digit() || b".-".contains(&byte));
        // Unlisted top-level labels are no public suffix to libsoup, so a
        // parent must keep two labels. soup3 0.9's `tld_get_base_domain`
        // would be simpler but returns a pointer into a freed temporary.
        let parent = self.host.strip_suffix(rp_id).is_some_and(|prefix| prefix.ends_with('.')) && rp_id.contains('.');
        valid && (self.host == rp_id || parent) && !soup::tld_domain_is_public_suffix(rp_id)
    }
}

#[cfg(test)]
mod tests {
    use super::Origin;

    #[test]
    fn serializes_secure_origins() {
        let origin = Origin::of("https://Login.Pomlet.test/path?q").unwrap();
        assert_eq!(origin.serialized, "https://login.pomlet.test");
        assert_eq!(Origin::of("https://a.test:8443/").unwrap().serialized, "https://a.test:8443");
        assert_eq!(Origin::of("http://a.test/"), None);
        assert_eq!(Origin::of("https://127.0.0.1/"), None);
    }

    #[test]
    fn limits_relying_parties() {
        let origin = Origin::of("https://login.pomlet.test/").unwrap();
        assert!(origin.permits("pomlet.test"));
        assert!(origin.permits("login.pomlet.test"));
        assert!(!origin.permits("test"));
        assert!(!origin.permits("unrelated.test"));
        assert!(!origin.permits("gin.pomlet.test"));
        assert!(!Origin::of("https://example.co.uk/").unwrap().permits("co.uk"));
    }
}
