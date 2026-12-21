use crate::business::RepositoryError;

pub fn to_repository_error(error: sqlx::Error) -> RepositoryError {
    match &error {
        sqlx::Error::Database(database_error)
            if database_error.is_foreign_key_violation() || database_error.is_check_violation() =>
        {
            RepositoryError::CorruptRecord(error.to_string())
        }
        sqlx::Error::ColumnDecode { .. } | sqlx::Error::Decode(_) => {
            RepositoryError::CorruptRecord(error.to_string())
        }
        _ => RepositoryError::Unavailable(error.to_string()),
    }
}
