//! Shared HTTP adapters. Feature rules, codes and application ports belong elsewhere.

mod errors;
mod parameters;
mod request;
mod request_id;

pub use errors::ApiError;
pub use parameters::{read_path, read_query};
pub use request::{JsonBodyPolicy, read_json};
pub use request_id::{
    REQUEST_ID_HEADER, RandomRequestIds, RequestId, RequestIdSource, with_request_ids,
};
