use crate::toml;
use std::collections::BTreeMap;
use std::env;
use std::fs;
use std::path::{Path, PathBuf};

#[derive(Clone, Debug)]
pub struct Theme {
    pub name: String,
    pub description: String,
    pub variant: String,
    pub font: String,
    pub font_mono: String,
    pub default_wallpaper: Option<String>,
    pub dir: PathBuf,
    pub gaps_in: i32,
    pub gaps_out: i32,
    pub rounding: i32,
    pub active_border: String,
    pub inactive_border: String,
    pub colors: BTreeMap<String, String>,
}

impl Theme {
    pub fn color(&self, key: &str, fallback: &str) -> String {
        self.colors
            .get(key)
            .cloned()
            .unwrap_or_else(|| fallback.to_string())
    }

    pub fn load(dir: &Path) -> Result<Self, String> {
        let path = dir.join("theme.toml");
        let content = fs::read_to_string(&path)
            .map_err(|e| format!("failed to read {}: {e}", path.display()))?;
        let map = toml::parse(&content)
            .map_err(|e| format!("invalid TOML in {}: {e}", path.display()))?;

        let name = map
            .get("name")
            .cloned()
            .or_else(|| dir.file_name().map(|s| s.to_string_lossy().to_string()))
            .ok_or_else(|| format!("missing theme name in {}", path.display()))?;

        let mut colors = BTreeMap::new();
        for (k, v) in &map {
            if let Some(ck) = k.strip_prefix("colors.") {
                colors.insert(ck.to_string(), v.clone());
            }
        }

        let int_or = |k: &str, default: i32| -> i32 {
            map.get(k).and_then(|v| v.parse().ok()).unwrap_or(default)
        };

        Ok(Self {
            name: name.clone(),
            description: map.get("description").cloned().unwrap_or(name),
            variant: map
                .get("variant")
                .cloned()
                .unwrap_or_else(|| "dark".to_string()),
            font: map
                .get("font")
                .cloned()
                .unwrap_or_else(|| "JetBrainsMono Nerd Font".to_string()),
            font_mono: map
                .get("font_mono")
                .cloned()
                .unwrap_or_else(|| "JetBrainsMono Nerd Font Mono".to_string()),
            default_wallpaper: map.get("default_wallpaper").cloned(),
            dir: dir.to_path_buf(),
            gaps_in: int_or("hyprland.gaps_in", 4),
            gaps_out: int_or("hyprland.gaps_out", 6),
            rounding: int_or("hyprland.rounding", 10),
            active_border: map
                .get("hyprland.active_border")
                .cloned()
                .unwrap_or_else(|| "ffffffff".to_string()),
            inactive_border: map
                .get("hyprland.inactive_border")
                .cloned()
                .unwrap_or_else(|| "363636cc".to_string()),
            colors,
        })
    }

    pub fn resolve_default_wallpaper(&self) -> Option<PathBuf> {
        let wp_name = self.default_wallpaper.as_deref()?;
        let in_theme = self.dir.join("wallpapers").join(wp_name);
        if in_theme.is_file() {
            return Some(in_theme);
        }
        let in_data = data_home().join("wallpapers").join(wp_name);
        if in_data.is_file() {
            return Some(in_data);
        }
        None
    }
}

pub fn config_home() -> PathBuf {
    env::var_os("XDG_CONFIG_HOME")
        .map(PathBuf::from)
        .filter(|p| !p.as_os_str().is_empty())
        .or_else(|| env::var_os("HOME").map(|h| PathBuf::from(h).join(".config")))
        .expect("HOME or XDG_CONFIG_HOME must be set")
}

pub fn data_home() -> PathBuf {
    env::var_os("XDG_DATA_HOME")
        .map(PathBuf::from)
        .filter(|p| !p.as_os_str().is_empty())
        .or_else(|| env::var_os("HOME").map(|h| PathBuf::from(h).join(".local/share")))
        .expect("HOME or XDG_DATA_HOME must be set")
}

pub fn state_home() -> PathBuf {
    env::var_os("XDG_STATE_HOME")
        .map(PathBuf::from)
        .filter(|p| !p.as_os_str().is_empty())
        .or_else(|| env::var_os("HOME").map(|h| PathBuf::from(h).join(".local/state")))
        .expect("HOME or XDG_STATE_HOME must be set")
}

pub fn themes_dir() -> PathBuf {
    config_home().join("theme-switcher/themes")
}

pub fn list_themes() -> Result<Vec<Theme>, String> {
    let dir = themes_dir();
    if !dir.is_dir() {
        return Ok(Vec::new());
    }
    let mut themes = Vec::new();
    let entries = fs::read_dir(&dir)
        .map_err(|e| format!("failed to read {}: {e}", dir.display()))?;
    for entry in entries.flatten() {
        let path = entry.path();
        if path.is_dir() && path.join("theme.toml").is_file() {
            themes.push(Theme::load(&path)?);
        }
    }
    themes.sort_by(|a, b| a.name.cmp(&b.name));
    Ok(themes)
}

pub fn find_theme(name: &str) -> Result<Theme, String> {
    let dir = themes_dir().join(name);
    if dir.join("theme.toml").is_file() {
        return Theme::load(&dir);
    }
    Err(format!(
        "theme '{name}' not found under {}",
        themes_dir().display()
    ))
}

pub fn list_wallpapers(active_theme: Option<&Theme>) -> Vec<PathBuf> {
    let mut roots = Vec::new();
    if let Some(theme) = active_theme {
        roots.push(theme.dir.join("wallpapers"));
    }
    roots.push(data_home().join("wallpapers"));

    let mut files = Vec::new();
    for root in roots {
        let Ok(entries) = fs::read_dir(root) else {
            continue;
        };
        for entry in entries.flatten() {
            let path = entry.path();
            if !path.is_file() {
                continue;
            }
            let Some(ext) = path.extension().and_then(|e| e.to_str()) else {
                continue;
            };
            if matches!(
                ext.to_ascii_lowercase().as_str(),
                "jpg" | "jpeg" | "png" | "webp"
            ) {
                files.push(path);
            }
        }
    }
    files.sort();
    files.dedup();
    files
}
