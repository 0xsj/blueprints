use std::collections::BTreeMap;

use blueprints_shared::errors::{Failure, Kind};
use serde::{Deserialize, Serialize};

pub const MAX_SCORE: i64 = 1_000_000_000;
pub const MAX_BOARDS: usize = 128;
pub const MAX_PLAYERS: usize = 10_000;

#[derive(Debug, Clone, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct BoardDefinition {
    pub id: String,
    pub higher_is_better: bool,
    #[serde(default = "minimum_score")]
    pub min_score: i64,
    #[serde(default = "maximum_score")]
    pub max_score: i64,
}

fn minimum_score() -> i64 {
    -MAX_SCORE
}

fn maximum_score() -> i64 {
    MAX_SCORE
}

pub fn demo_boards() -> Vec<BoardDefinition> {
    [("demo-score", true), ("demo-time", false)]
        .into_iter()
        .map(|(id, higher_is_better)| BoardDefinition {
            id: id.into(),
            higher_is_better,
            min_score: -MAX_SCORE,
            max_score: MAX_SCORE,
        })
        .collect()
}

#[derive(Debug, PartialEq, Eq)]
pub enum Error {
    InvalidId,
    InvalidConfiguration,
    BoardNotFound,
    PlayerNotFound,
    ScoreOutOfRange,
    BoardFull,
}

impl std::fmt::Display for Error {
    fn fmt(&self, formatter: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        formatter.write_str(match self {
            Self::InvalidId => {
                "IDs must contain 1–64 lowercase ASCII letters, digits, hyphens or underscores."
            }
            Self::InvalidConfiguration => {
                "Configure 1–128 unique boards with ordered score ranges inside ±1,000,000,000."
            }
            Self::BoardNotFound => "The board does not exist.",
            Self::PlayerNotFound => "The player has no score on this board.",
            Self::ScoreOutOfRange => "The score is outside this board's admitted range.",
            Self::BoardFull => "The board cannot accept another player.",
        })
    }
}

impl std::error::Error for Error {}

// Transitional mapping at the current service boundary. Module extraction
// will put use-case failure mapping in the application layer.
impl From<Error> for Failure {
    fn from(error: Error) -> Self {
        let (kind, code) = match error {
            Error::InvalidId => (Kind::Invalid, "invalid_id"),
            Error::InvalidConfiguration => (Kind::Internal, "invalid_configuration"),
            Error::BoardNotFound => (Kind::NotFound, "board_not_found"),
            Error::PlayerNotFound => (Kind::NotFound, "player_not_found"),
            Error::ScoreOutOfRange => (Kind::Invalid, "score_out_of_range"),
            Error::BoardFull => (Kind::Unavailable, "board_full"),
        };
        Self::new(kind, code, error.to_string())
    }
}

fn validate_id(id: &str) -> Result<(), Error> {
    if (1..=64).contains(&id.len())
        && id
            .bytes()
            .all(|byte| byte.is_ascii_lowercase() || byte.is_ascii_digit() || b"-_".contains(&byte))
    {
        Ok(())
    } else {
        Err(Error::InvalidId)
    }
}

#[derive(Debug, Serialize)]
pub struct Entry {
    pub player_id: String,
    pub score: i64,
    pub rank: usize,
}

#[derive(Debug, Serialize)]
pub struct Submission {
    pub improved: bool,
    pub entry: Entry,
}

struct Board {
    definition: BoardDefinition,
    scores: BTreeMap<String, i64>,
}

impl Board {
    fn better(&self, candidate: i64, previous: i64) -> bool {
        if self.definition.higher_is_better {
            candidate > previous
        } else {
            candidate < previous
        }
    }

    fn entry(&self, player_id: &str) -> Result<Entry, Error> {
        let score = *self.scores.get(player_id).ok_or(Error::PlayerNotFound)?;
        Ok(Entry {
            player_id: player_id.into(),
            score,
            rank: 1 + self
                .scores
                .values()
                .filter(|&&other| self.better(other, score))
                .count(),
        })
    }
}

/// Process-local state. No file, clock, network or account assumptions.
pub struct Leaderboards {
    boards: BTreeMap<String, Board>,
}

impl Leaderboards {
    pub fn new(definitions: Vec<BoardDefinition>) -> Result<Self, Error> {
        if definitions.is_empty() || definitions.len() > MAX_BOARDS {
            return Err(Error::InvalidConfiguration);
        }
        let mut boards = BTreeMap::new();
        for definition in definitions {
            validate_id(&definition.id)?;
            if definition.min_score < -MAX_SCORE
                || definition.max_score > MAX_SCORE
                || definition.min_score > definition.max_score
                || boards.contains_key(&definition.id)
            {
                return Err(Error::InvalidConfiguration);
            }
            boards.insert(
                definition.id.clone(),
                Board {
                    definition,
                    scores: BTreeMap::new(),
                },
            );
        }
        Ok(Self { boards })
    }

    pub fn definitions(&self) -> Vec<&BoardDefinition> {
        self.boards
            .values()
            .map(|board| &board.definition)
            .collect()
    }

    pub fn submit(
        &mut self,
        board_id: &str,
        player_id: &str,
        score: i64,
    ) -> Result<Submission, Error> {
        validate_id(board_id)?;
        validate_id(player_id)?;
        let board = self.boards.get_mut(board_id).ok_or(Error::BoardNotFound)?;
        if !(board.definition.min_score..=board.definition.max_score).contains(&score) {
            return Err(Error::ScoreOutOfRange);
        }
        let previous = board.scores.get(player_id);
        if previous.is_none() && board.scores.len() >= MAX_PLAYERS {
            return Err(Error::BoardFull);
        }
        let improved = previous.is_none_or(|&previous| board.better(score, previous));
        if improved {
            board.scores.insert(player_id.into(), score);
        }
        Ok(Submission {
            improved,
            entry: board.entry(player_id)?,
        })
    }

    pub fn player(&self, board_id: &str, player_id: &str) -> Result<Entry, Error> {
        validate_id(board_id)?;
        validate_id(player_id)?;
        self.boards
            .get(board_id)
            .ok_or(Error::BoardNotFound)?
            .entry(player_id)
    }

    pub fn top(&self, board_id: &str, limit: usize) -> Result<Vec<Entry>, Error> {
        validate_id(board_id)?;
        let board = self.boards.get(board_id).ok_or(Error::BoardNotFound)?;
        // BTreeMap's player ID order is retained for equal scores by stable sort.
        let mut scores: Vec<_> = board.scores.iter().collect();
        scores.sort_by(|(_, left), (_, right)| {
            if board.definition.higher_is_better {
                right.cmp(left)
            } else {
                left.cmp(right)
            }
        });
        let mut previous = None;
        let mut rank = 0;
        Ok(scores
            .into_iter()
            .take(limit)
            .enumerate()
            .map(|(index, (player_id, &score))| {
                if previous != Some(score) {
                    rank = index + 1;
                    previous = Some(score);
                }
                Entry {
                    player_id: player_id.clone(),
                    score,
                    rank,
                }
            })
            .collect())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn invalid_board_configuration_is_refused() {
        assert!(Leaderboards::new(vec![]).is_err());
        let definition = demo_boards().remove(0);
        assert!(Leaderboards::new(vec![definition.clone(); MAX_BOARDS + 1]).is_err());
        assert!(Leaderboards::new(vec![definition.clone(), definition.clone()]).is_err());
        for (min_score, max_score) in [(2, 1), (-MAX_SCORE - 1, 0), (0, MAX_SCORE + 1)] {
            assert!(
                Leaderboards::new(vec![BoardDefinition {
                    min_score,
                    max_score,
                    ..definition.clone()
                }])
                .is_err()
            );
        }
    }

    #[test]
    fn full_board_still_accepts_improvements_but_refuses_new_players() {
        let mut store = Leaderboards::new(demo_boards()).unwrap();
        let board = store.boards.get_mut("demo-score").unwrap();
        for index in 0..MAX_PLAYERS {
            board.scores.insert(format!("player-{index}"), 0);
        }
        assert!(matches!(
            store.submit("demo-score", "new", 1),
            Err(Error::BoardFull)
        ));
        assert!(store.submit("demo-score", "player-0", 1).unwrap().improved);
        assert_eq!(store.player("demo-score", "player-0").unwrap().rank, 1);
    }
}
