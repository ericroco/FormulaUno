use tokio::net::TcpListener;
use tracing_subscriber::EnvFilter;

use crate::business::RaceService;
use crate::config::{AppConfig, ConfigError};
use crate::persistence::{PgRaceRepository, connect_pool, run_migrations};
use crate::presentation::build_router;

const DEFAULT_LOG_FILTER: &str = "info";

#[derive(Debug, thiserror::Error)]
pub enum StartupError {
    #[error("configuración inválida: {0}")]
    Config(#[from] ConfigError),
    #[error("no se pudo conectar a PostgreSQL: {0}")]
    Database(#[from] sqlx::Error),
    #[error("no se pudieron aplicar las migraciones: {0}")]
    Migration(#[from] sqlx::migrate::MigrateError),
    #[error("error de red del servidor HTTP: {0}")]
    Io(#[from] std::io::Error),
}

pub fn init_tracing() {
    let filter =
        EnvFilter::try_from_default_env().unwrap_or_else(|_| EnvFilter::new(DEFAULT_LOG_FILTER));
    tracing_subscriber::fmt().with_env_filter(filter).init();
}

pub async fn run(config: AppConfig) -> Result<(), StartupError> {
    let pool = connect_pool(&config.database_url, config.database_max_connections).await?;
    run_migrations(&pool).await?;
    tracing::info!("migraciones aplicadas");
    let service = RaceService::new(PgRaceRepository::new(pool.clone()));
    let router = build_router(service);
    let listener = TcpListener::bind(config.bind_addr).await?;
    tracing::info!(bind_addr = %config.bind_addr, "servidor Formula Uno escuchando");
    axum::serve(listener, router)
        .with_graceful_shutdown(shutdown_signal())
        .await?;
    pool.close().await;
    tracing::info!("servidor detenido de forma ordenada");
    Ok(())
}

async fn shutdown_signal() {
    let ctrl_c = async {
        if let Err(error) = tokio::signal::ctrl_c().await {
            tracing::error!(%error, "no se pudo escuchar Ctrl+C");
            std::future::pending::<()>().await;
        }
    };
    #[cfg(unix)]
    let terminate = async {
        match tokio::signal::unix::signal(tokio::signal::unix::SignalKind::terminate()) {
            Ok(mut stream) => {
                stream.recv().await;
            }
            Err(error) => {
                tracing::error!(%error, "no se pudo escuchar SIGTERM");
                std::future::pending::<()>().await;
            }
        }
    };
    #[cfg(not(unix))]
    let terminate = std::future::pending::<()>();
    tokio::select! {
        () = ctrl_c => {},
        () = terminate => {},
    }
    tracing::info!("señal de apagado recibida");
}
