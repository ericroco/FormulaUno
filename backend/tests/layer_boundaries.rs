use std::fs;
use std::path::{Path, PathBuf};

const FORBIDDEN_CRATES_IN_BUSINESS: [&str; 2] = ["axum", "sqlx"];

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
    let path_prefix = format!("{crate_name}::");
    let use_statement = format!("use {crate_name}");
    let extern_statement = format!("extern crate {crate_name}");
    trimmed.starts_with(&use_statement)
        || trimmed.starts_with(&extern_statement)
        || trimmed.contains(&path_prefix)
}

#[test]
fn business_layer_never_imports_axum_or_sqlx() {
    let business_directory = Path::new(env!("CARGO_MANIFEST_DIR")).join("src/business");
    let violations: Vec<String> = rust_files_under(&business_directory)
        .into_iter()
        .flat_map(|file| {
            let source = fs::read_to_string(&file).expect("archivo legible");
            source
                .lines()
                .enumerate()
                .flat_map(|(line_index, line)| {
                    FORBIDDEN_CRATES_IN_BUSINESS
                        .iter()
                        .filter(|crate_name| mentions_crate(line, crate_name))
                        .map(|crate_name| {
                            format!("{}:{} usa {crate_name}", file.display(), line_index + 1)
                        })
                        .collect::<Vec<_>>()
                })
                .collect::<Vec<_>>()
        })
        .collect();
    assert!(
        violations.is_empty(),
        "la capa business no puede depender de axum ni sqlx:\n{}",
        violations.join("\n")
    );
}

#[test]
fn boundary_check_detects_forbidden_imports() {
    assert!(mentions_crate("use axum::Router;", "axum"));
    assert!(mentions_crate("    let pool = sqlx::PgPool::connect(url);", "sqlx"));
    assert!(!mentions_crate("use crate::business::RaceService;", "axum"));
}
