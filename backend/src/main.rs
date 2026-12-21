use std::process::ExitCode;

use formula_uno_backend::config::AppConfig;
use formula_uno_backend::startup::{StartupError, init_tracing, run};

async fn start() -> Result<(), StartupError> {
    let config = AppConfig::from_env()?;
    run(config).await
}

#[tokio::main]
async fn main() -> ExitCode {
    init_tracing();
    match start().await {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            tracing::error!(%error, "el backend terminó con error");
            ExitCode::FAILURE
        }
    }
}
