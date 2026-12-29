use crate::theme::state_home;
use crate::toml;
use std::fs;
use std::path::PathBuf;

#[derive(Clone, Debug, Default)]
pub struct State {
    pub theme: Option<String>,
    pub wallpaper: Option<String>,
}

pub fn state_dir() -> PathBuf {
    state_home().join("theme-switcher")
}

pub fn state_path() -> PathBuf {
    state_dir().join("state.toml")
}

impl State {
    pub fn load() -> Self {
        let Ok(content) = fs::read_to_string(state_path()) else {
            return Self::default();
        };
        let Ok(map) = toml::parse(&content) else {
            return Self::default();
        };
        Self {
            theme: map.get("theme").cloned().filter(|s| !s.is_empty()),
            wallpaper: map.get("wallpaper").cloned().filter(|s| !s.is_empty()),
        }
    }

    pub fn save(&self) -> Result<(), String> {
        let dir = state_dir();
        fs::create_dir_all(&dir)
            .map_err(|e| format!("failed to create {}: {e}", dir.display()))?;
        let mut out = String::new();
        if let Some(theme) = &self.theme {
            out.push_str(&format!("theme = \"{}\"\n", toml::escape_string(theme)));
        }
        if let Some(wallpaper) = &self.wallpaper {
            out.push_str(&format!(
                "wallpaper = \"{}\"\n",
                toml::escape_string(wallpaper)
            ));
        }
        fs::write(state_path(), out)
            .map_err(|e| format!("failed to write {}: {e}", state_path().display()))
    }
}
