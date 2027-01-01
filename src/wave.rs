use serde::{Deserialize, Serialize};
use serde_json::Value;

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Choice {
    pub name: String,
    pub seed: String,
}
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Group {
    pub key: String,
    pub name: String,
    pub choices: Vec<Choice>,
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
pub struct WheelPreset {
    pub id: String,
    pub name: String,
    pub description: String,
    pub style: String,
    pub entity_type: String,
    pub cover_url: String,
    pub color: String,
    pub seeds: Vec<String>,
}

fn normalize_cover_url(uri: &str) -> String {
    let trimmed = uri.trim();
    if trimmed.is_empty() {
        return String::new();
    }
    let with_scheme = if trimmed.starts_with("http://") || trimmed.starts_with("https://") {
        trimmed.to_string()
    } else {
        format!("https://{}", trimmed.trim_start_matches('/'))
    };
    with_scheme.replace("%%", "200x200")
}

/// Parses quick wave presets ("wheel") from `POST /wheel/new`.
/// Keeps only `type == "WAVE"` entries with non-empty server-supplied `seeds`.
pub fn wheel_presets(response: &Value) -> Vec<WheelPreset> {
    let Some(items) = response["items"].as_array() else {
        return Vec::new();
    };
    items
        .iter()
        .filter_map(|item| {
            if item["type"].as_str() != Some("WAVE") {
                return None;
            }
            let id = item["id"].as_str()?.trim();
            let wave = &item["data"]["wave"];
            let name = wave["name"].as_str()?.trim();
            if id.is_empty() || name.is_empty() {
                return None;
            }
            let seeds: Vec<String> = wave["seeds"]
                .as_array()?
                .iter()
                .filter_map(|s| {
                    let seed = s.as_str()?.trim();
                    (!seed.is_empty() && seed.len() <= 256).then(|| seed.to_string())
                })
                .collect();
            if seeds.is_empty() {
                return None;
            }
            let description = item["description"]
                .as_str()
                .or_else(|| wave["description"].as_str())
                .unwrap_or("")
                .trim()
                .to_string();
            let style = item["style"]
                .as_str()
                .unwrap_or("DEFAULT")
                .trim()
                .to_string();
            let agent = &item["data"]["agent"];
            let entity_type = agent["entity"]["type"]
                .as_str()
                .unwrap_or("")
                .trim()
                .to_string();
            let cover_url = agent["cover"]["uri"]
                .as_str()
                .map(normalize_cover_url)
                .unwrap_or_default();
            let color = agent["cover"]["color"]
                .as_str()
                .unwrap_or("")
                .trim()
                .to_string();
            Some(WheelPreset {
                id: id.to_string(),
                name: name.to_string(),
                description,
                style,
                entity_type,
                cover_url,
                color,
                seeds,
            })
        })
        .take(30)
        .collect()
}

pub fn find_wheel_preset<'a>(presets: &'a [WheelPreset], id: &str) -> Option<&'a WheelPreset> {
    presets.iter().find(|p| p.id == id)
}

/// Only expose options with an explicit session seed supplied by the server.
/// In particular, do not guess seeds for old numeric mood/energy scales.
pub fn groups(response: &Value) -> Vec<Group> {
    let mut groups = Vec::new();
    if let Some(restrictions) = response["settingRestrictions"].as_object() {
        for (key, value) in restrictions {
            let Some(values) = value["possibleValues"]
                .as_array()
                .or_else(|| value["values"].as_array())
            else {
                continue;
            };
            let choices: Vec<_> = values
                .iter()
                .filter_map(|v| {
                    let seed = v["serializedSeed"].as_str()?;
                    let name = v["name"].as_str()?;
                    // The UI already provides an explicit "Без фильтра" option.
                    if v["unspecified"].as_bool() == Some(true)
                        || matches!(
                            name.trim().to_lowercase().as_str(),
                            "любое" | "любой" | "любая" | "любые"
                        )
                    {
                        return None;
                    }
                    (!seed.is_empty() && seed.len() <= 256 && !name.is_empty()).then(|| Choice {
                        name: name.into(),
                        seed: seed.into(),
                    })
                })
                .take(60)
                .collect();
            if !choices.is_empty() {
                groups.push(Group {
                    key: key.clone(),
                    name: value["name"]
                        .as_str()
                        .unwrap_or(match key.as_str() {
                            "diversity" => "Разнообразие",
                            "language" => "Язык",
                            "moodEnergy" => "Настроение",
                            "mood" => "Настроение",
                            "energy" => "Энергия",
                            _ => key,
                        })
                        .into(),
                    choices,
                });
            }
        }
    }
    groups
}

pub fn validate(
    groups: &[Group],
    selections: &std::collections::HashMap<String, String>,
) -> anyhow::Result<Vec<String>> {
    let mut seeds = Vec::new();
    for (key, seed) in selections {
        anyhow::ensure!(
            groups
                .iter()
                .any(|g| &g.key == key && g.choices.iter().any(|c| &c.seed == seed)),
            "Фильтр больше недоступен. Обновите настройки волны."
        );
        seeds.push(seed.clone());
    }
    seeds.sort();
    seeds.dedup();
    Ok(seeds)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;
    #[test]
    fn uses_server_seeds_and_rejects_unknown_choices() {
        let groups = groups(&json!({"settingRestrictions": {
            "diversity": {"name": "Разнообразие", "possibleValues": [
                {"name": "Открытия", "serializedSeed": "settingDiversity:discover"},
                {"name": "Old option", "value": "guess"}]},
            "energy": {"type": "discrete-scale", "min": {"value": 0}, "max": {"value": 4}}
        }}));
        assert_eq!(groups.len(), 1);
        assert_eq!(groups[0].choices.len(), 1);
        let selected = std::collections::HashMap::from([(
            "diversity".into(),
            "settingDiversity:discover".into(),
        )]);
        assert_eq!(
            validate(&groups, &selected).unwrap(),
            vec!["settingDiversity:discover"]
        );
        assert!(
            validate(
                &groups,
                &std::collections::HashMap::from([("diversity".into(), "bad:seed".into())])
            )
            .is_err()
        );
    }

    #[test]
    fn omits_unspecified_options_but_keeps_real_filters() {
        let result = groups(&json!({"settingRestrictions": {
            "language": {"possibleValues": [
                {"name": "Любой", "serializedSeed": "language:any"},
                {"name": "По умолчанию", "serializedSeed": "language:default", "unspecified": true},
                {"name": "Русский", "serializedSeed": "language:ru"}
            ]},
            "mood": {"possibleValues": [
                {"name": "Любое", "serializedSeed": "mood:any"},
                {"name": "Спокойное", "serializedSeed": "mood:calm"}
            ]}
        }}));
        assert_eq!(result.len(), 2);
        assert!(result.iter().all(|g| g.choices.len() == 1));
        assert!(
            validate(&result, &std::collections::HashMap::new())
                .unwrap()
                .is_empty()
        );
        assert!(
            validate(
                &result,
                &std::collections::HashMap::from([("language".into(), "language:any".into())])
            )
            .is_err()
        );
    }

    #[test]
    fn parses_wheel_presets_and_ignores_promo_items() {
        let presets = wheel_presets(&json!({
            "wheelId": "w-1",
            "items": [
                {
                    "id": "artist-tracks:15970138",
                    "type": "WAVE",
                    "style": "DEFAULT",
                    "description": "Артист",
                    "data": {
                        "wave": {
                            "name": "дипинс",
                            "seeds": ["artist-tracks:15970138"]
                        },
                        "agent": {
                            "cover": {
                                "uri": "music-avatars.music.yandex.net/get-music-content/1/%%",
                                "color": "#EFE7E8"
                            },
                            "entity": { "type": "artist" }
                        }
                    }
                },
                {
                    "id": "mood:happy,activity:party",
                    "type": "WAVE",
                    "style": "DEFAULT",
                    "data": {
                        "wave": {
                            "name": "Крутой настрой",
                            "description": "Моя волна под настроение",
                            "seeds": ["mood:happy", "activity:party"]
                        },
                        "agent": {
                            "cover": {
                                "uri": "https://avatars.mds.yandex.net/get-music-misc/2/%%",
                                "color": "#112233"
                            }
                        }
                    }
                },
                {
                    "id": "unboxing26",
                    "type": "PROMO_LINK",
                    "style": "PROMO",
                    "data": { "title": "Итоги года 2026" }
                }
            ]
        }));
        assert_eq!(presets.len(), 2);
        assert_eq!(presets[0].id, "artist-tracks:15970138");
        assert_eq!(presets[0].entity_type, "artist");
        assert_eq!(
            presets[0].cover_url,
            "https://music-avatars.music.yandex.net/get-music-content/1/200x200"
        );
        assert_eq!(presets[1].seeds, vec!["mood:happy", "activity:party"]);
        assert_eq!(presets[1].description, "Моя волна под настроение");
        assert!(find_wheel_preset(&presets, "mood:happy,activity:party").is_some());
        assert!(find_wheel_preset(&presets, "unboxing26").is_none());
    }
}
