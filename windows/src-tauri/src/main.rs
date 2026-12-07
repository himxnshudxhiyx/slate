// Slate for Windows: a Rust shell around the web UI in ../ui.
// Notes live in one JSON file in %APPDATA%\com.himanshu.slate\notes.json.
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

use std::{fs, io, path::PathBuf};
use tauri::{AppHandle, Manager};

fn store(app: &AppHandle) -> Result<PathBuf, String> {
    let dir = app.path().app_data_dir().map_err(|e| e.to_string())?;
    fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    Ok(dir.join("notes.json"))
}

/// The saved notes, or "" on first launch.
#[tauri::command]
fn load(app: AppHandle) -> Result<String, String> {
    match fs::read_to_string(store(&app)?) {
        Ok(text) => Ok(text),
        Err(e) if e.kind() == io::ErrorKind::NotFound => Ok(String::new()),
        Err(e) => Err(e.to_string()),
    }
}

/// Written to a temp file first, then renamed over the old one, so a crash
/// mid-write can't leave half a file.
#[tauri::command]
fn save(app: AppHandle, data: String) -> Result<(), String> {
    let path = store(&app)?;
    let tmp = path.with_extension("json.tmp");
    fs::write(&tmp, data).map_err(|e| e.to_string())?;
    fs::rename(&tmp, &path).map_err(|e| e.to_string())
}

/// A copy of the notes on every launch; the seven most recent are kept.
fn backup(app: &AppHandle) -> Result<(), String> {
    let path = store(app)?;
    if !path.exists() {
        return Ok(());
    }
    let dir = path.with_file_name("Backups");
    fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    let stamp = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_err(|e| e.to_string())?
        .as_secs();
    fs::copy(&path, dir.join(format!("notes-{stamp}.json"))).map_err(|e| e.to_string())?;

    let mut old: Vec<PathBuf> = fs::read_dir(&dir)
        .map_err(|e| e.to_string())?
        .filter_map(|e| e.ok().map(|e| e.path()))
        .filter(|p| p.file_name().is_some_and(|n| n.to_string_lossy().starts_with("notes-")))
        .collect();
    old.sort();
    old.reverse();
    for stale in old.iter().skip(7) {
        let _ = fs::remove_file(stale);
    }
    Ok(())
}

fn main() {
    tauri::Builder::default()
        .setup(|app| {
            if let Err(e) = backup(app.handle()) {
                eprintln!("Slate: backup failed: {e}");
            }
            Ok(())
        })
        .invoke_handler(tauri::generate_handler![load, save])
        .run(tauri::generate_context!())
        .expect("error while running Slate");
}
