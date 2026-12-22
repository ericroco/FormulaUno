use std::sync::Arc;

use axum::Router;
use axum::extract::DefaultBodyLimit;
use axum::routing::{get, post};
use tower_http::trace::TraceLayer;

use super::health_handler::{health, method_not_allowed, route_not_found};
use super::lap_handler::register_lap;
use super::leaderboard_handler::leaderboard;
use super::sync_handler::sync_batch;
use crate::business::{RaceRepository, RaceService};

pub const MAX_REQUEST_BODY_BYTES: usize = 256 * 1024;

pub fn build_router<R: RaceRepository>(service: RaceService<R>) -> Router {
    Router::new()
        .route("/health", get(health))
        .route("/laps", post(register_lap::<R>))
        .route("/sync/batch", post(sync_batch::<R>))
        .route("/leaderboard", get(leaderboard::<R>))
        .method_not_allowed_fallback(method_not_allowed)
        .fallback(route_not_found)
        .layer(DefaultBodyLimit::max(MAX_REQUEST_BODY_BYTES))
        .layer(TraceLayer::new_for_http())
        .with_state(Arc::new(service))
}
