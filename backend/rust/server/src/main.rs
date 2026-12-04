use std::{env, net::SocketAddr};

use blueprints_backend::{
    leaderboard::{Leaderboards, demo_boards},
    router,
};

fn loopback_address(value: &str) -> Result<SocketAddr, Box<dyn std::error::Error>> {
    let address: SocketAddr = value.parse()?;
    if !address.ip().is_loopback() {
        return Err(
            "BLUEPRINTS_BACKEND_ADDR must use a loopback IP for this local service.".into(),
        );
    }
    Ok(address)
}

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    let address = match env::var("BLUEPRINTS_BACKEND_ADDR") {
        Ok(value) => loopback_address(&value)?,
        Err(env::VarError::NotPresent) => loopback_address("127.0.0.1:8080")?,
        Err(error) => return Err(error.into()),
    };
    let definitions = match env::var("BLUEPRINTS_BACKEND_BOARDS") {
        Ok(path) => serde_json::from_slice(&std::fs::read(path)?)?,
        Err(env::VarError::NotPresent) => demo_boards(),
        Err(error) => return Err(error.into()),
    };
    let app = router(Leaderboards::new(definitions)?);
    let listener = tokio::net::TcpListener::bind(address).await?;
    println!(
        "Blueprints local backend listening on http://{} (in-memory)",
        listener.local_addr()?
    );
    axum::serve(listener, app)
        .with_graceful_shutdown(async {
            if let Err(error) = tokio::signal::ctrl_c().await {
                eprintln!("Could not listen for Ctrl-C: {error}");
            }
        })
        .await?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::loopback_address;

    #[test]
    fn only_explicit_loopback_addresses_are_admitted() {
        for value in ["127.0.0.1:8080", "127.0.0.2:0", "[::1]:8080"] {
            assert!(loopback_address(value).is_ok(), "{value}");
        }
        for value in [
            "0.0.0.0:8080",
            "[::]:8080",
            "192.168.1.2:8080",
            "localhost:8080",
            "oops",
        ] {
            assert!(loopback_address(value).is_err(), "{value}");
        }
    }
}
