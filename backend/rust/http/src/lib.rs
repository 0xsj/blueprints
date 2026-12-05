//! Shared HTTP adapters. Feature rules, codes and application ports belong elsewhere.

mod errors;
mod request;

pub use errors::ApiError;
pub use request::{JsonBodyPolicy, read_json};
