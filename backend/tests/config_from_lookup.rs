use std::collections::HashMap;
use std::net::SocketAddr;

use formula_uno_backend::config::{AppConfig, ConfigError};

const SAMPLE_DATABASE_URL: &str = "postgres://usuario:clave@localhost:5432/formula_uno";

fn lookup_from(pairs: &[(&str, &str)]) -> impl Fn(&str) -> Option<String> {
    let values: HashMap<String, String> = pairs
        .iter()
        .map(|(name, value)| ((*name).to_owned(), (*value).to_owned()))
        .collect();
    move |name| values.get(name).cloned()
}

#[test]
fn fails_without_database_url() {
    let result = AppConfig::from_lookup(lookup_from(&[]));
    assert_eq!(result, Err(ConfigError::MissingDatabaseUrl));
}

#[test]
fn fails_with_blank_database_url() {
    let result = AppConfig::from_lookup(lookup_from(&[("DATABASE_URL", "   ")]));
    assert_eq!(result, Err(ConfigError::MissingDatabaseUrl));
}

#[test]
fn uses_default_bind_addr() {
    let config = AppConfig::from_lookup(lookup_from(&[("DATABASE_URL", SAMPLE_DATABASE_URL)]))
        .expect("configuración válida");
    assert_eq!(
        config.bind_addr,
        "0.0.0.0:8080".parse::<SocketAddr>().expect("dirección")
    );
    assert_eq!(config.database_max_connections, 5);
}

#[test]
fn reads_custom_values() {
    let config = AppConfig::from_lookup(lookup_from(&[
        ("DATABASE_URL", SAMPLE_DATABASE_URL),
        ("BIND_ADDR", "127.0.0.1:9090"),
        ("DATABASE_MAX_CONNECTIONS", "12"),
    ]))
    .expect("configuración válida");
    assert_eq!(
        config.bind_addr,
        "127.0.0.1:9090".parse::<SocketAddr>().expect("dirección")
    );
    assert_eq!(config.database_max_connections, 12);
}

#[test]
fn rejects_invalid_bind_addr() {
    let result = AppConfig::from_lookup(lookup_from(&[
        ("DATABASE_URL", SAMPLE_DATABASE_URL),
        ("BIND_ADDR", "no-es-direccion"),
    ]));
    assert_eq!(
        result,
        Err(ConfigError::InvalidBindAddr("no-es-direccion".to_owned()))
    );
}

#[test]
fn rejects_non_numeric_max_connections() {
    let result = AppConfig::from_lookup(lookup_from(&[
        ("DATABASE_URL", SAMPLE_DATABASE_URL),
        ("DATABASE_MAX_CONNECTIONS", "muchas"),
    ]));
    assert_eq!(
        result,
        Err(ConfigError::InvalidMaxConnections("muchas".to_owned()))
    );
}

#[test]
fn rejects_zero_max_connections() {
    let result = AppConfig::from_lookup(lookup_from(&[
        ("DATABASE_URL", SAMPLE_DATABASE_URL),
        ("DATABASE_MAX_CONNECTIONS", "0"),
    ]));
    assert_eq!(
        result,
        Err(ConfigError::InvalidMaxConnections("0".to_owned()))
    );
}

#[test]
fn debug_output_hides_database_url() {
    let config = AppConfig::from_lookup(lookup_from(&[("DATABASE_URL", SAMPLE_DATABASE_URL)]))
        .expect("configuración válida");
    let rendered = format!("{config:?}");
    assert!(!rendered.contains("clave"));
    assert!(rendered.contains("<oculto>"));
}
