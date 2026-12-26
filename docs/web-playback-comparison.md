# Прослушивание в Chromium и ymusic

В локальном HAR от 26 декабря из 906 записей отобраны 45 по пути запроса. Интервал между первым и последним совпадением — 106,66 с. Все 28 основных запросов и 17 предварительных OPTIONS получили HTTP 200. Запись начинается с уже идущего прослушивания. Выводы относятся только к этому интервалу.

## Веб-клиент

| Метод и путь | Число | OPTIONS | Параметры и ответ |
|---|---:|---:|---|
| POST /rotor/session/new | 2 | 1 | JSON. Ответ содержит acceptedSeeds, batchId, descriptionSeed, pumpkin, radioSessionId, sequence, terminated, wave, offlineRecommenderData, interactive |
| POST /rotor/session/{session}/tracks | 4 | 2 | JSON. В ответе batchId, pumpkin, sequence, terminated, unknownSession, offlineRecommenderData |
| POST /rotor/session/{session}/feedback | 11 | 2 | JSON. Ответ `{}` |
| POST /plays | 9 | 9 | Query `clientNow`. Ответ — JSON-строка `"ok"` |
| POST /play-audio (метод из ymusic) | 0 | 0 | В HAR нет вызовов. Метод, формат и статус веб-клиента неизвестны |
| GET /music-history | 1 | 1 | Query `fullModelsCount=25`, без тела. В ответе массив historyTabs |
| POST /music-history/items | 2 | 1 | JSON. В ответе массив items |

У остальных наблюдавшихся основных запросов параметров в строке запроса нет. OPTIONS учитываются отдельно от событий плеера.

### Хронология

Время в секундах от первого совпадения по startedDateTime, округление до сотых. Близкие отметки не доказывают, что один запрос ждал ответа другого. Буквы обозначают треки только в этом отчёте. Время в последнем столбце — totalPlayedSeconds.

| +с | Путь | Событие или состав | Трек | Сыграно, с |
|---:|---|---|---|---:|
| 0.00 | /plays | finish | A | 1.194 |
| 21.34 | /plays | skip | B | 20.178 |
| 41.60 | /plays | finish | C | 17.095 |
| 41.60 | /plays | other_track | C | 17.095 |
| 41.60 | /rotor/session/new | queue[0], interactive = false | — | — |
| 43.52 | /rotor/session/{session}/feedback | radioStarted | — | — |
| 43.81 | /rotor/session/{session}/feedback | trackStarted | D | — |
| 53.24 | /music-history | fullModelsCount = 25 | — | — |
| 59.41 | /music-history/items | items[25] | — | — |
| 60.81 | /music-history/items | items[24] | — | — |
| 75.29 | /rotor/session/{session}/tracks | queue[2], feedbacks[0] = skip | D | 31.754 |
| 75.29 | /plays | skip | D | 31.759 |
| 75.87 | /rotor/session/{session}/feedback | trackStarted | E | — |
| 76.56 | /rotor/session/{session}/feedback | skip | E | 0.685 |
| 76.72 | /rotor/session/new | queue[2], interactive = true | — | — |
| 77.31 | /plays | other_track | E | 1.446 |
| 78.62 | /rotor/session/{session}/feedback | radioStarted | — | — |
| 78.91 | /rotor/session/{session}/feedback | trackStarted | F | — |
| 82.09 | /rotor/session/{session}/feedback | like | F | — |
| 88.45 | /rotor/session/{session}/tracks | queue[2], feedbacks[0] = skip | F | 9.84 |
| 88.45 | /plays | skip | F | 9.843 |
| 88.97 | /rotor/session/{session}/feedback | trackStarted | G | — |
| 91.83 | /rotor/session/{session}/tracks | queue[2], feedbacks[0] = skip | G | 2.874 |
| 91.84 | /plays | skip | G | 2.877 |
| 92.42 | /rotor/session/{session}/feedback | trackStarted | H | — |
| 105.65 | /rotor/session/{session}/feedback | dislike | H | 2.255 |
| 106.09 | /rotor/session/{session}/tracks | queue[2] | — | — |
| 106.10 | /plays | dislike | H | 2.255 |
| 106.66 | /rotor/session/{session}/feedback | trackStarted | I | — |

### Что видно при сопоставлении

- При трёх пропусках веб-клиент включил skip в feedbacks запроса /tracks. Почти одновременно ушёл /plays с причиной skip. Отдельного /feedback для этих пропусков нет. При смене сессии для E отдельно ушёл skip, затем /new и /plays с other_track.
- Для dislike сначала ушёл /feedback, затем /tracks только с queue и /plays с причиной dislike. После like пропуск произошёл через 6,36 с. Это разные события.
- Во всех пяти сопоставленных парах завершения D–H совпали batchId и трек. В Rotor поле trackId имеет вид `трек:альбом`, а в /plays компоненты переданы раздельно. Время могло отличаться, особенно для E.
- Для C два POST /plays с одинаковыми playId, треком и длительностью имели разные timestamp и причины finish и other_track. Во втором отсутствовал startTimestamp. По HTTP 200 нельзя определить, сколько записей сервер засчитал.
- Для D при seek=true суммарно сыграно 31,759 с, конечная позиция около 3,278 с. Эти величины нельзя подменять друг другом. Отдельного trackFinished в этом интервале нет.

### Структура JSON веб-запросов

Строки в угловых скобках заменяют исходные значения. Числа и логические значения в схеме /plays показывают тип. Заголовки, адреса, данные пользователя, устройства и реальные идентификаторы исключены.

**Создание сессии**. В первом запросе queue пустая, во втором содержит две строки и interactive равен true.

```json
{"seeds":["<string>"],"queue":[],"includeTracksInResponse":true,"includeWaveModel":true,"interactive":false}
```

**Догрузка и встроенный пропуск**. В четвёртом запросе поле feedbacks отсутствовало.

```json
{"queue":["<string>","<string>"],"feedbacks":[{"batchId":"<string>","event":{"type":"skip","timestamp":"<string>","trackId":"<трек:альбом>","totalPlayedSeconds":31.754},"from":"<string>"}]}
```

**Отдельный feedback**. Варианты тела приведены по одному на строку. У like структура совпала с trackStarted, у dislike — со skip.

```jsonl
{"event":{"type":"radioStarted","timestamp":"<string>","from":"<string>"},"from":"<string>"}
{"event":{"type":"trackStarted","timestamp":"<string>","trackId":"<трек:альбом>"},"batchId":"<string>","from":"<string>"}
{"event":{"type":"skip","timestamp":"<string>","trackId":"<трек:альбом>","totalPlayedSeconds":0.685},"batchId":"<string>","from":"<string>"}
```

**Прослушивание**. Во всех девяти телах был один элемент. Первые четыре не содержали radioSessionId, batchId, isFromAutoflow и isFromPumpkin, а contextItem был null. В остальных пяти contextItem был строкой.

```json
{
  "plays": [{
    "playId":"<string>", "from":"<string>", "totalPlayedSeconds":0.0,
    "endPositionSeconds":0.0, "trackLengthSeconds":0.0, "timestamp":"<string>",
    "albumId":"<string>", "context":"<string>", "contextItem":"<string>",
    "addTracksToPlayerTime":"<string>", "fromCache":false, "isRestored":false,
    "audioAuto":"<string>", "audioOutputName":"<string>", "audioOutputType":"<string>",
    "trackId":"<string>", "radioSessionId":"<string>", "batchId":"<string>",
    "isFromAutoflow":false, "isFromPumpkin":false, "seek":true, "pause":false,
    "startTimestamp":"<string>", "maxPlayerStage":"<string>", "isRepeated":false,
    "changeReason":"skip", "isLivePlayableIndex":false
  }]
}
```

**История**. После GET клиент запросил детали двумя партиями по 25 и 24 элемента. Ниже объединены типы элементов. У плейлиста удалено поле владельца.

```json
{"items":[
  {"type":"track","data":{"itemId":{"trackId":"<string>","albumId":"<string>"}}},
  {"type":"playlist","data":{"itemId":{"kind":0}}},
  {"type":"wave","data":{"itemId":{"seeds":["<seed>"]}}}
]}
```

## Отличия от ymusic

1. В /new веб-клиент дополнительно передаёт queue, includeWaveModel и interactive. В /tracks умеет объединять очередь с feedbacks. При сравнении числа пропусков нужно учитывать оба пути доставки.
2. Веб-клиент передаёт from в корне каждого отдельного feedback и внутри event для radioStarted. В ymusic корневой from добавляется только для radioStarted. В наблюдавшихся событиях Rotor не было trackLengthSeconds.
3. Веб-клиент передаёт seek, pause, isRestored, параметры аудиовыхода и другие признаки из схемы выше. В HAR отсутствует startPositionSeconds, который добавляет ymusic. Веб-клиент передавал доли секунды точнее десятых.
4. Для истории веб-клиент запрашивал 25 полных моделей и догружал детали через /music-history/items. В методе music_history у ymusic указан лимит 40.
5. Все /plays успешны. Условий для проверки резервного /play-audio в записи нет. По одному HAR нельзя установить обязательность дополнительных полей или их влияние на учёт прослушиваний.

## ymusic по исходному коду

Сведения ниже получены из [api.rs](../src/api.rs), [core.rs](../src/core.rs) и [telemetry.rs](../src/telemetry.rs). Значения идентификаторов и времени опущены.

| Метод и путь | Параметры и тело |
|---|---|
| POST /rotor/session/new | JSON `{"seeds":["string"],"includeTracksInResponse":true}` |
| POST /rotor/session/{session}/tracks | JSON `{"queue":["string"]}` |
| POST /rotor/session/{session}/feedback | JSON `{"event":{"type":"string","timestamp":"string"}}`. В event возможны trackId (строка), totalPlayedSeconds и trackLengthSeconds (числа). В корне возможны batchId и from. |
| POST /plays | В строке запроса clientNow. В JSON массив plays с одной записью. Схема ниже. |
| POST /play-audio | Форма с полями track-id, from-cache, from, play-id, timestamp, client-now, start-timestamp, track-length-seconds, total-played-seconds, start-position-seconds, end-position-seconds, change-reason. Возможны album-id, context, playlist-id, context-item, radio-session-id и batch-id. Поле пользователя исключено из отчёта. |
| GET /music-history | Параметр fullModelsCount=40. |

### Тело /plays

Строки обозначают типы. Время воспроизведения и позиции указаны в секундах. Нули служат примерами чисел.

```json
{
  "plays": [{
    "playId": "string",
    "trackId": "string",
    "from": "string",
    "fromCache": false,
    "timestamp": "string",
    "startTimestamp": "string",
    "trackLengthSeconds": 0,
    "totalPlayedSeconds": 0,
    "startPositionSeconds": 0,
    "endPositionSeconds": 0,
    "context": "string",
    "changeReason": "string"
  }]
}
```

В зависимости от контекста добавляются albumId, contextItem, playlistId, radioSessionId и batchId. Время clientNow передаётся только в строке запроса.

### Порядок событий

При запуске «Моей волны» создаётся сессия и формируется radioStarted. После фактического начала звука следует trackStarted. При завершении или пропуске формируются trackFinished или skip и запись прослушивания. Догрузка очереди и чтение истории выполняются отдельно.

ymusic сначала отправляет запись в /plays. Только HTTP 404, 405 или 501 запускают переход на /play-audio. Это условия в коде. Сетевые запросы самого ymusic в этой проверке не измерялись.
