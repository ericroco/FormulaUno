use std::fmt;
use std::net::SocketAddr;

const DATABASE_URL_VARIABLE: &str = "DATABASE_URL";
const BIND_ADDR_VARIABLE: &str = "BIND_ADDR";
const MAX_CONNECTIONS_VARIABLE: &str = "DATABASE_MAX_CONNECTIONS";
const DEFAULT_BIND_ADDR: &str = "0.0.0.0:8080";
const DEFAULT_MAX_CONNECTIONS: u32 = 5;

#[derive(Debug, Clone, PartialEq, Eq, thiserror::Error)]
pub enum ConfigError {
    #[error("falta la variable de entorno {DATABASE_URL_VARIABLE}")]
    MissingDatabaseUrl,
    #[error("{BIND_ADDR_VARIABLE} no es una dirección válida (recibido: {0})")]
    InvalidBindAddr(String),
    #[error("{MAX_CONNECTIONS_VARIABLE} debe ser un entero mayor que cero (recibido: {0})")]
    InvalidMaxConnections(String),
}

#[derive(Clone, PartialEq, Eq)]
pub struct AppConfig {
    pub database_url: String,
    pub bind_addr: SocketAddr,
    pub database_max_connections: u32,
}

impl fmt::Debug for AppConfig {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter
            .debug_struct("AppConfig")
            .field("database_url", &"<oculto>")
            .field("bind_addr", &self.bind_addr)
            .field("database_max_connections", &self.database_max_connections)
            .finish()
    }
}

impl AppConfig {
    pub fn from_env() -> Result<Self, ConfigError> {
        Self::from_lookup(|name| std::env::var(name).ok())
    }

    pub fn from_lookup(lookup: impl Fn(&str) -> Option<String>) -> Result<Self, ConfigError> {
        let database_url = lookup(DATABASE_URL_VARIABLE)
            .filter(|value| !value.trim().is_empty())
            .ok_or(ConfigError::MissingDatabaseUrl)?;
        let raw_bind_addr =
            lookup(BIND_ADDR_VARIABLE).unwrap_or_else(|| DEFAULT_BIND_ADDR.to_owned());
        let bind_addr = raw_bind_addr
            .trim()
            .parse::<SocketAddr>()
            .map_err(|_| ConfigError::InvalidBindAddr(raw_bind_addr.clone()))?;
        let database_max_connections = lookup(MAX_CONNECTIONS_VARIABLE)
            .map(|raw| parse_max_connections(&raw))
            .transpose()?
            .unwrap_or(DEFAULT_MAX_CONNECTIONS);
        Ok(Self {
            database_url,
            bind_addr,
            database_max_connections,
        })
    }
}

fn parse_max_connections(raw: &str) -> Result<u32, ConfigError> {
    raw.trim()
        .parse::<u32>()
        .ok()
        .filter(|value| *value > 0)
        .ok_or_else(|| ConfigError::InvalidMaxConnections(raw.to_owned()))
}
