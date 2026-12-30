// Copyright (c) 2026 Blacknon. All rights reserved.
// Use of this source code is governed by an MIT license
// that can be found in the LICENSE file.

use super::{Input, InputAction, InputEventContents, InputType, Keymap, DEFAULT_KEYMAP};
use crossterm::event::{Event, KeyEvent, KeyModifiers, MouseEvent};
use serde::de::{value::Error as KeymapError, Deserialize, Error as _, IntoDeserializer};
use std::collections::HashMap;
use std::str::Chars;

// Keep INI escapes so that punctuation such as \: and \= can itself be bound.
fn read_field(chars: &mut Chars<'_>, delimiters: &[char]) -> Result<String, KeymapError> {
    let mut field = String::new();
    while let Some(ch) = chars.next() {
        if delimiters.contains(&ch) {
            return Ok(field);
        }
        if ch != '\\' {
            field.push(ch);
            continue;
        }
        field.push(match chars.next() {
            Some('x') => {
                let mut code = 0;
                for _ in 0..4 {
                    let digit = chars
                        .next()
                        .and_then(|c| c.to_digit(16))
                        .ok_or_else(|| KeymapError::custom("invalid hex escape"))?;
                    code = code * 16 + digit;
                }
                char::from_u32(code).ok_or_else(|| KeymapError::custom("invalid code point"))?
            }
            Some('0') => '\0',
            Some('a') => '\x07',
            Some('b') => '\x08',
            Some('t') => '\t',
            Some('r') => '\r',
            Some('n') => '\n',
            Some(other) => other,
            None => return Err(KeymapError::custom("incomplete escape")),
        });
    }
    if !delimiters.is_empty() {
        return Err(KeymapError::custom("missing separator or closing quote"));
    }
    Ok(field)
}

fn parse_binding(line: &str) -> Result<(String, String), KeymapError> {
    let mut chars = line.trim().chars();
    if chars.as_str().starts_with('[') {
        return Err(KeymapError::custom("unexpected keymap section"));
    }
    let mut key = read_field(&mut chars, &['=', ':'])?;
    key.truncate(key.trim_end().len());

    let mut chars = chars.as_str().trim_start().chars();
    let mut action = String::new();
    while let Some(quote @ ('"' | '\'')) = chars.clone().next() {
        chars.next();
        action.push_str(&read_field(&mut chars, &[quote])?);
    }
    action.push_str(&read_field(&mut chars, &[])?);
    Ok((key, action))
}

fn create_keymap<'a>(
    mut keymap: Keymap,
    options: impl IntoIterator<Item = &'a str>,
) -> Result<Keymap, KeymapError> {
    // Merge repeated bindings before validating actions, as with the original INI options.
    let mut bindings = HashMap::new();
    for line in options.into_iter().flat_map(str::lines) {
        if line.trim().is_empty() || line.starts_with(['#', ';']) {
            continue;
        }

        let (key, action) = parse_binding(line)?;
        bindings.insert(key, action);
    }

    for (key, action) in bindings {
        let input = Input::deserialize(key.into_deserializer())?;
        let action = InputAction::deserialize(action.into_deserializer())?;
        let event = match input.input {
            InputType::Key(key) => Event::Key(KeyEvent::new(key.code, key.modifiers)),
            InputType::Mouse(mouse) => Event::Mouse(MouseEvent {
                kind: mouse.action,
                column: 0,
                row: 0,
                modifiers: KeyModifiers::empty(),
            }),
        };
        keymap.insert(event, InputEventContents { input, action });
    }

    Ok(keymap)
}

pub fn generate_keymap(keymap_options: Vec<&str>) -> Result<Keymap, KeymapError> {
    create_keymap(default_keymap(), keymap_options)
}

pub fn default_keymap() -> Keymap {
    match create_keymap(Keymap::new(), DEFAULT_KEYMAP) {
        Ok(keymap) => keymap,
        Err(err) => {
            eprintln!("Failed to load default keymap: {err}");
            Keymap::new()
        }
    }
}
