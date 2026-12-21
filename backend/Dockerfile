FROM rust:1-slim-trixie AS builder
WORKDIR /app
COPY Cargo.toml Cargo.lock build.rs ./
COPY migrations ./migrations
COPY src ./src
RUN --mount=type=cache,target=/usr/local/cargo/registry \
    --mount=type=cache,target=/app/target \
    cargo build --release --locked && \
    cp target/release/formula_uno_backend /usr/local/bin/formula_uno_backend

FROM debian:trixie-slim
RUN useradd --system --uid 10001 formulauno
COPY --from=builder /usr/local/bin/formula_uno_backend /usr/local/bin/formula_uno_backend
USER formulauno
EXPOSE 8080
ENV BIND_ADDR=0.0.0.0:8080
CMD ["formula_uno_backend"]
