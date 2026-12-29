use crate::state::State;
use crate::theme::{list_themes, list_wallpapers, find_theme};
use std::io::Write;
use std::process::{Command, Stdio};

fn rofi_pick(prompt: &str, items: &[String]) -> Result<Option<String>, String> {
    let mut child = Command::new("rofi")
        .args(["-dmenu", "-i", "-p", prompt])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
        .map_err(|e| format!("failed to launch rofi: {e}"))?;

    if let Some(mut stdin) = child.stdin.take() {
        for item in items {
            let _ = writeln!(stdin, "{item}");
        }
    }
    let output = child
        .wait_with_output()
        .map_err(|e| format!("rofi failed: {e}"))?;
    if !output.status.success() {
        return Ok(None);
    }
    let selected = String::from_utf8_lossy(&output.stdout).trim().to_string();
    if selected.is_empty() {
        Ok(None)
    } else {
        Ok(Some(selected))
    }
}

pub fn run_menu() -> Result<Option<MenuAction>, String> {
    let sections = vec![
        "Themes".to_string(),
        "Wallpapers".to_string(),
        "Random wallpaper".to_string(),
        "Waybar opacity".to_string(),
    ];
    let Some(section) = rofi_pick("Theme Switcher", &sections)? else {
        return Ok(None);
    };

    match section.as_str() {
        "Themes" => {
            let state = State::load();
            let themes = list_themes()?;
            let items: Vec<String> = themes
                .iter()
                .map(|t| {
                    if state.theme.as_deref() == Some(t.name.as_str()) {
                        format!("{}  [active]  ({})", t.name, t.description)
                    } else {
                        format!("{}  ({})", t.name, t.description)
                    }
                })
                .collect();
            let Some(choice) = rofi_pick("Theme", &items)? else {
                return Ok(None);
            };
            let name = choice.split_whitespace().next().unwrap_or("").to_string();
            Ok(Some(MenuAction::Theme(name)))
        }
        "Wallpapers" => {
            let state = State::load();
            let active = state.theme.as_deref().and_then(|n| find_theme(n).ok());
            let wallpapers = list_wallpapers(active.as_ref());
            let items: Vec<String> = wallpapers
                .iter()
                .map(|p| p.to_string_lossy().to_string())
                .collect();
            let Some(choice) = rofi_pick("Wallpaper", &items)? else {
                return Ok(None);
            };
            Ok(Some(MenuAction::Wallpaper(choice)))
        }
        "Random wallpaper" => Ok(Some(MenuAction::Wallpaper("random".to_string()))),
        "Waybar opacity" => {
            let items = vec![
                "solid (100%)".to_string(),
                "semi (65%)".to_string(),
                "transparent (0%)".to_string(),
            ];
            let Some(choice) = rofi_pick("Waybar opacity", &items)? else {
                return Ok(None);
            };
            let mode = choice.split_whitespace().next().unwrap_or("solid");
            Ok(Some(MenuAction::Waybar(mode.to_string())))
        }
        _ => Ok(None),
    }
}

pub enum MenuAction {
    Theme(String),
    Wallpaper(String),
    Waybar(String),
}
