use crate::theme::state_home;
use crate::toml;
use std::fs;
use std::path::PathBuf;

#[derive(Clone, Debug, Default)]
pub struct State {
    pub theme: Option<String>,
    pub wallpaper: Option<String>,
    pub waybar_opacity: Option<f32>,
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
            waybar_opacity: map
                .get("waybar_opacity")
                .and_then(|v| v.parse::<f32>().ok())
                .map(|v| v.clamp(0.0, 1.0)),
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
        if let Some(opacity) = self.waybar_opacity {
            out.push_str(&format!("waybar_opacity = {:.2}\n", opacity.clamp(0.0, 1.0)));
        }
        fs::write(state_path(), out)
            .map_err(|e| format!("failed to write {}: {e}", state_path().display()))
    }
}
