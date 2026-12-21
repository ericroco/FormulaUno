use std::fs;
use std::path::{Path, PathBuf};

enum Forbidden {
    Crate(&'static str),
    Layer(&'static str),
}

impl Forbidden {
    fn is_mentioned_in(&self, line: &str) -> bool {
        match self {
            Self::Crate(crate_name) => mentions_crate(line, crate_name),
            Self::Layer(layer_name) => mentions_layer(line, layer_name),
        }
    }

    fn name(&self) -> &'static str {
        match self {
            Self::Crate(name) | Self::Layer(name) => name,
        }
    }
}

fn rust_files_under(directory: &Path) -> Vec<PathBuf> {
    let entries = fs::read_dir(directory).expect("directorio legible");
    entries
        .map(|entry| entry.expect("entrada legible").path())
        .flat_map(|path| {
            if path.is_dir() {
                rust_files_under(&path)
            } else if path.extension().is_some_and(|extension| extension == "rs") {
                vec![path]
            } else {
                Vec::new()
            }
        })
        .collect()
}

fn mentions_crate(line: &str, crate_name: &str) -> bool {
    let trimmed = line.trim_start();
    trimmed.starts_with(&format!("use {crate_name}"))
        || trimmed.starts_with(&format!("extern crate {crate_name}"))
        || trimmed.contains(&format!("{crate_name}::"))
}

fn mentions_layer(line: &str, layer_name: &str) -> bool {
    line.contains(&format!("crate::{layer_name}"))
        || line.contains(&format!("super::{layer_name}"))
        || line.contains(&format!("formula_uno_backend::{layer_name}"))
}

fn violations_in_layer(layer_name: &str, forbidden: &[Forbidden]) -> Vec<String> {
    let layer_directory = Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("src")
        .join(layer_name);
    rust_files_under(&layer_directory)
        .into_iter()
        .flat_map(|file| {
            let source = fs::read_to_string(&file).expect("archivo legible");
            source
                .lines()
                .enumerate()
                .flat_map(|(line_index, line)| {
                    forbidden
                        .iter()
                        .filter(|rule| rule.is_mentioned_in(line))
                        .map(|rule| {
                            format!("{}:{} usa {}", file.display(), line_index + 1, rule.name())
                        })
                        .collect::<Vec<_>>()
                })
                .collect::<Vec<_>>()
        })
        .collect()
}

fn assert_no_violations(layer_name: &str, violations: &[String]) {
    assert!(
        violations.is_empty(),
        "la capa {layer_name} cruza una frontera prohibida:\n{}",
        violations.join("\n")
    );
}

#[test]
fn business_layer_does_not_import_axum_or_sqlx() {
    let forbidden = [Forbidden::Crate("axum"), Forbidden::Crate("sqlx")];
    assert_no_violations("business", &violations_in_layer("business", &forbidden));
}

#[test]
fn persistence_layer_does_not_reference_axum_or_presentation() {
    let forbidden = [Forbidden::Crate("axum"), Forbidden::Layer("presentation")];
    assert_no_violations(
        "persistence",
        &violations_in_layer("persistence", &forbidden),
    );
}

#[test]
fn presentation_layer_does_not_reference_sqlx_or_persistence() {
    let forbidden = [Forbidden::Crate("sqlx"), Forbidden::Layer("persistence")];
    assert_no_violations(
        "presentation",
        &violations_in_layer("presentation", &forbidden),
    );
}

#[test]
fn boundary_check_detects_forbidden_references() {
    assert!(mentions_crate("use axum::Router;", "axum"));
    assert!(mentions_crate(
        "    let pool = sqlx::PgPool::connect(url);",
        "sqlx"
    ));
    assert!(!mentions_crate("use crate::business::RaceService;", "axum"));
    assert!(mentions_layer(
        "use crate::persistence::PgRaceRepository;",
        "persistence"
    ));
    assert!(!mentions_layer(
        "use crate::business::RaceService;",
        "persistence"
    ));
}
