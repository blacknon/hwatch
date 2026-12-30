// Copyright (c) 2026 Blacknon. All rights reserved.
// Use of this source code is governed by an MIT license
// that can be found in the LICENSE file.

use similar::{Change, ChangeTag, DiffTag, TextDiff};
use std::borrow::Cow;

use super::HistorySummary;

impl HistorySummary {
    pub fn calc(&mut self, src: &str, dest: &str, enable_char_diff: bool, ignore_spaceblock: bool) {
        *self = Self::init();
        let (src, dest) = if ignore_spaceblock {
            (
                Cow::Owned(hwatch_diffmode::normalize_space_blocks(src)),
                Cow::Owned(hwatch_diffmode::normalize_space_blocks(dest)),
            )
        } else {
            (Cow::Borrowed(src), Cow::Borrowed(dest))
        };
        let line_diff = TextDiff::from_lines(src.as_ref(), dest.as_ref());

        // A replacement contributes both removed and added lines.
        for op in line_diff.ops() {
            if op.tag() != DiffTag::Equal {
                self.line_rem += op.old_range().len() as u64;
                self.line_add += op.new_range().len() as u64;
            }
        }

        if enable_char_diff {
            let (char_add, char_rem) = calc_char_diff(line_diff.iter_all_changes());
            self.char_add = char_add as u64;
            self.char_rem = char_rem as u64;
        }
    }
}

pub(super) fn calc_char_diff<'a>(
    change_set: impl Iterator<Item = Change<&'a str>>,
) -> (usize, usize) {
    let mut char_add = 0;
    let mut char_rem = 0;

    let mut remove_changes = Vec::new();
    let mut insert_changes = Vec::new();
    let mut previous_tag = ChangeTag::Equal;

    for change in change_set {
        match change.tag() {
            ChangeTag::Delete => {
                if previous_tag == ChangeTag::Insert && !remove_changes.is_empty() {
                    get_char_diff(
                        &mut remove_changes,
                        &mut insert_changes,
                        &mut char_add,
                        &mut char_rem,
                    );
                }
                remove_changes.push(change);
            }
            ChangeTag::Insert => {
                if previous_tag == ChangeTag::Delete && !insert_changes.is_empty() {
                    get_char_diff(
                        &mut remove_changes,
                        &mut insert_changes,
                        &mut char_add,
                        &mut char_rem,
                    );
                }
                insert_changes.push(change);
            }
            ChangeTag::Equal => {
                if previous_tag != ChangeTag::Equal {
                    get_char_diff(
                        &mut remove_changes,
                        &mut insert_changes,
                        &mut char_add,
                        &mut char_rem,
                    );
                }
            }
        }
        previous_tag = change.tag();
    }

    if !remove_changes.is_empty() || !insert_changes.is_empty() {
        get_char_diff(
            &mut remove_changes,
            &mut insert_changes,
            &mut char_add,
            &mut char_rem,
        );
    }

    (char_add, char_rem)
}

fn get_char_diff(
    remove_changes: &mut Vec<Change<&str>>,
    insert_changes: &mut Vec<Change<&str>>,
    char_add: &mut usize,
    char_rem: &mut usize,
) {
    let remove_string: String = remove_changes.iter().map(|c| c.value()).collect();
    let insert_string: String = insert_changes.iter().map(|c| c.value()).collect();

    let char_diff_set = TextDiff::from_chars(&remove_string, &insert_string);
    for char_change in char_diff_set.iter_all_changes() {
        let length = char_change.value().len();
        match char_change.tag() {
            ChangeTag::Insert => *char_add += length,
            ChangeTag::Delete => *char_rem += length,
            _ => {}
        }
    }

    remove_changes.clear();
    insert_changes.clear();
}
