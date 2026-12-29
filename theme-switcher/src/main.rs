mod apply;
mod menu;
mod state;
mod theme;
mod toml;

use std::env;
use std::path::PathBuf;
use std::process;
use std::time::{SystemTime, UNIX_EPOCH};

fn usage() {
    println!(
        "Usage: theme-switcher <command>\n\n\
         Commands:\n\
           list                         List available themes\n\
           set <theme>                  Apply theme (and its default wallpaper if set)\n\
           wallpaper <path|next|random> Switch wallpaper without changing theme\n\
           menu                         Open rofi dmenu picker\n\
           restore                      Re-apply last saved theme and wallpaper\n\
           -h, --help                   Show this help"
    );
}

fn cmd_list() -> Result<(), String> {
    let state = state::State::load();
    let themes = theme::list_themes()?;
    if themes.is_empty() {
        println!("No themes found in {}", theme::themes_dir().display());
        return Ok(());
    }
    for t in themes {
        let marker = if state.theme.as_deref() == Some(t.name.as_str()) {
            "*"
        } else {
            " "
        };
        println!("{marker} {:<20} [{}] {}", t.name, t.variant, t.description);
    }
    Ok(())
}

fn cmd_set(name: &str) -> Result<(), String> {
    let t = theme::find_theme(name)?;
    let wp = t.resolve_default_wallpaper();
    apply::apply_theme(&t, wp.as_deref())?;
    let state = state::State {
        theme: Some(t.name.clone()),
        wallpaper: wp
            .as_ref()
            .map(|p| p.to_string_lossy().to_string())
            .or_else(|| state::State::load().wallpaper),
    };
    state.save()?;
    println!("Applied theme: {}", t.name);
    Ok(())
}

fn cmd_wallpaper(arg: &str) -> Result<(), String> {
    let mut state = state::State::load();
    let active_theme = state
        .theme
        .as_deref()
        .and_then(|n| theme::find_theme(n).ok());

    let selected: PathBuf = match arg {
        "next" | "random" => {
            let wallpapers = theme::list_wallpapers(active_theme.as_ref());
            if wallpapers.is_empty() {
                return Err("no wallpapers found".to_string());
            }
            if arg == "next" {
                let cur = state.wallpaper.as_deref().unwrap_or("");
                let idx = wallpapers
                    .iter()
                    .position(|p| p.to_string_lossy() == cur)
                    .map(|i| (i + 1) % wallpapers.len())
                    .unwrap_or(0);
                wallpapers[idx].clone()
            } else {
                let nanos = SystemTime::now()
                    .duration_since(UNIX_EPOCH)
                    .map(|d| d.subsec_nanos() as usize)
                    .unwrap_or(0);
                wallpapers[nanos % wallpapers.len()].clone()
            }
        }
        path => PathBuf::from(path),
    };

    let bg = active_theme
        .as_ref()
        .map(|t| t.color("bg", "#000000"))
        .unwrap_or_else(|| "#000000".to_string());
    apply::apply_wallpaper(&selected, &bg)?;
    if let Some(t) = active_theme.as_ref() {
        apply::apply_hyprlock(t, Some(&selected))?;
    }
    state.wallpaper = Some(selected.to_string_lossy().to_string());
    state.save()?;
    println!("Applied wallpaper: {}", selected.display());
    Ok(())
}

fn cmd_restore() -> Result<(), String> {
    let state = state::State::load();
    let Some(theme_name) = state.theme.as_deref() else {
        if let Some(wp) = state.wallpaper.as_deref() {
            apply::apply_wallpaper(PathBuf::from(wp).as_path(), "#000000")?;
        }
        return Ok(());
    };
    let t = theme::find_theme(theme_name)?;
    let wp = state
        .wallpaper
        .as_deref()
        .map(PathBuf::from)
        .filter(|p| p.is_file())
        .or_else(|| t.resolve_default_wallpaper());
    apply::apply_theme(&t, wp.as_deref())
}

fn run() -> Result<(), String> {
    let args: Vec<String> = env::args().skip(1).collect();
    match args.first().map(String::as_str) {
        Some("list") => cmd_list(),
        Some("set") => {
            let name = args.get(1).ok_or("usage: theme-switcher set <theme>")?;
            cmd_set(name)
        }
        Some("wallpaper") => {
            let target = args
                .get(1)
                .ok_or("usage: theme-switcher wallpaper <path|next|random>")?;
            cmd_wallpaper(target)
        }
        Some("menu") => {
            if let Some(action) = menu::run_menu()? {
                match action {
                    menu::MenuAction::Theme(name) => cmd_set(&name)?,
                    menu::MenuAction::Wallpaper(wp) => cmd_wallpaper(&wp)?,
                }
            }
            Ok(())
        }
        Some("restore") => cmd_restore(),
        Some("-h" | "--help") | None => {
            usage();
            Ok(())
        }
        Some(other) => Err(format!("unknown command: {other}")),
    }
}

fn main() {
    if let Err(err) = run() {
        eprintln!("theme-switcher: {err}");
        process::exit(1);
    }
}
