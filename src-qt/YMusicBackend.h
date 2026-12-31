#pragma once

#include <QDateTime>
#include <QObject>
#include <QString>
#include <QPointer>
#include <QTimer>
#include <QUrl>
#include <QVariantList>
#include "TrackModel.h"
#include "CardModel.h"
#include "playback/InteractionState.h"
#include "ymusic_core.h"

class YMusicBackend : public QObject {
    Q_OBJECT

    // Auth
    Q_PROPERTY(bool loggedIn READ loggedIn NOTIFY authChanged)
    Q_PROPERTY(bool authReady READ authReady NOTIFY authChanged)
    Q_PROPERTY(bool loginBusy READ loginBusy NOTIFY authChanged)
    Q_PROPERTY(QString loginCode READ loginCode NOTIFY authChanged)
    Q_PROPERTY(QString loginUrl READ loginUrl NOTIFY authChanged)
    Q_PROPERTY(QString userName READ userName NOTIFY authChanged)
    Q_PROPERTY(QString userAvatar READ userAvatar NOTIFY authChanged)
    Q_PROPERTY(bool userHasAvatar READ userHasAvatar NOTIFY authChanged)
    Q_PROPERTY(QString statusMessage READ statusMessage NOTIFY statusChanged)

    // View / Header
    Q_PROPERTY(int page READ page NOTIFY viewHeaderChanged)
    Q_PROPERTY(bool canGoBack READ canGoBack NOTIFY viewHeaderChanged)
    Q_PROPERTY(QString listTitle READ listTitle NOTIFY viewHeaderChanged)
    Q_PROPERTY(QString listCover READ listCover NOTIFY viewHeaderChanged)
    Q_PROPERTY(QString listSubtitle READ listSubtitle NOTIFY viewHeaderChanged)
    Q_PROPERTY(bool listLoading READ listLoading NOTIFY viewHeaderChanged)
    Q_PROPERTY(bool isArtistView READ isArtistView NOTIFY viewHeaderChanged)
    Q_PROPERTY(QString artistName READ artistName NOTIFY viewHeaderChanged)
    Q_PROPERTY(QString artistGenres READ artistGenres NOTIFY viewHeaderChanged)
    Q_PROPERTY(QString artistStats READ artistStats NOTIFY viewHeaderChanged)
    Q_PROPERTY(QString artistAvatar READ artistAvatar NOTIFY viewHeaderChanged)
    Q_PROPERTY(bool artistHasAvatar READ artistHasAvatar NOTIFY viewHeaderChanged)
    Q_PROPERTY(bool canStartArtistWave READ canStartArtistWave NOTIFY viewHeaderChanged)

    // Now Playing
    Q_PROPERTY(bool hasTrack READ hasTrack NOTIFY nowPlayingChanged)
    Q_PROPERTY(QString nowId READ nowId NOTIFY nowPlayingChanged)
    Q_PROPERTY(QString nowTitle READ nowTitle NOTIFY nowPlayingChanged)
    Q_PROPERTY(QString nowArtists READ nowArtists NOTIFY nowPlayingChanged)
    Q_PROPERTY(QVariantList nowArtistLinks READ nowArtistLinks NOTIFY nowPlayingChanged)
    Q_PROPERTY(QString nowAlbum READ nowAlbum NOTIFY nowPlayingChanged)
    Q_PROPERTY(QString nowCover READ nowCover NOTIFY nowPlayingChanged)
    Q_PROPERTY(bool hasCover READ hasCover NOTIFY nowPlayingChanged)
    Q_PROPERTY(QString durationText READ durationText NOTIFY nowPlayingChanged)
    Q_PROPERTY(bool nowLiked READ nowLiked NOTIFY nowPlayingChanged)
    Q_PROPERTY(bool nowHasArtist READ nowHasArtist NOTIFY nowPlayingChanged)
    Q_PROPERTY(bool nowHasAlbum READ nowHasAlbum NOTIFY nowPlayingChanged)
    Q_PROPERTY(bool nowIsAi READ nowIsAi NOTIFY nowPlayingChanged)

    // Progress
    Q_PROPERTY(qreal progress READ progress NOTIFY progressChanged)
    Q_PROPERTY(QString positionText READ positionText NOTIFY progressChanged)
    Q_PROPERTY(qreal positionSecs READ positionSecs NOTIFY progressChanged)
    Q_PROPERTY(qreal durationSecs READ durationSecs NOTIFY progressChanged)

    // Playback State
    Q_PROPERTY(bool playing READ playing NOTIFY playbackStateChanged)
    Q_PROPERTY(bool buffering READ buffering NOTIFY playbackStateChanged)
    Q_PROPERTY(qreal volume READ volume WRITE setVolume NOTIFY volumeChanged)
    Q_PROPERTY(bool shuffle READ shuffle NOTIFY playbackStateChanged)
    Q_PROPERTY(int repeatMode READ repeatMode NOTIFY playbackStateChanged)
    Q_PROPERTY(qreal tempo READ tempo WRITE setTempo NOTIFY tempoChanged)
    Q_PROPERTY(bool sleepTimerRunning READ sleepTimerRunning NOTIFY sleepTimerChanged)
    Q_PROPERTY(QDateTime sleepTimerDeadline READ sleepTimerDeadline NOTIFY sleepTimerChanged)
    Q_PROPERTY(int sleepTimerTotalSecs READ sleepTimerTotalSecs NOTIFY sleepTimerChanged)
    Q_PROPERTY(QString sleepTimerFade READ sleepTimerFade NOTIFY sleepTimerChanged)
    Q_PROPERTY(quint64 trackInstanceId READ trackInstanceId NOTIFY nowPlayingChanged)

    // Models
    Q_PROPERTY(TrackModel* tracks READ tracks CONSTANT)
    Q_PROPERTY(TrackModel* queue READ queue CONSTANT)
    Q_PROPERTY(CardModel* cards READ cards CONSTANT)
    Q_PROPERTY(TrackModel* history READ history CONSTANT)
    Q_PROPERTY(QString searchQuery READ searchQuery NOTIFY featuresChanged)
    Q_PROPERTY(QString searchFilter READ searchFilter NOTIFY featuresChanged)
    Q_PROPERTY(bool collectionDownloadable READ collectionDownloadable NOTIFY featuresChanged)
    Q_PROPERTY(QVariantMap batch READ batch NOTIFY featuresChanged)
    Q_PROPERTY(QVariantMap waveSettings READ waveSettings NOTIFY featuresChanged)
    Q_PROPERTY(QVariantList pinnedPlaylists READ pinnedPlaylists NOTIFY featuresChanged)
    Q_PROPERTY(QString activePlaylistKey READ activePlaylistKey NOTIFY featuresChanged)
    Q_PROPERTY(bool activePlaylistPinned READ activePlaylistPinned NOTIFY featuresChanged)
    Q_PROPERTY(bool isOwnPlaylist READ isOwnPlaylist NOTIFY featuresChanged)
    Q_PROPERTY(QString collectionKind READ collectionKind NOTIFY featuresChanged)
    Q_PROPERTY(bool collectionLiked READ collectionLiked NOTIFY featuresChanged)
    Q_PROPERTY(QString audioQuality READ audioQuality NOTIFY featuresChanged)
    Q_PROPERTY(QString downloadQuality READ downloadQuality NOTIFY featuresChanged)
    Q_PROPERTY(bool normalizeVolume READ normalizeVolume NOTIFY featuresChanged)
    Q_PROPERTY(QString aiMusicBehavior READ aiMusicBehavior NOTIFY featuresChanged)
    Q_PROPERTY(bool sloplessEnabled READ sloplessEnabled NOTIFY featuresChanged)
    Q_PROPERTY(bool yandexAiReduction READ yandexAiReduction NOTIFY featuresChanged)
    Q_PROPERTY(bool aiStrictTracks READ aiStrictTracks NOTIFY featuresChanged)
    Q_PROPERTY(bool showAiLabels READ showAiLabels NOTIFY featuresChanged)
    Q_PROPERTY(bool discordConnected READ discordConnected NOTIFY featuresChanged)
    Q_PROPERTY(QString discordStatus READ discordStatus NOTIFY featuresChanged)
    Q_PROPERTY(bool lastfmHasBuiltinKeys READ lastfmHasBuiltinKeys NOTIFY featuresChanged)
    Q_PROPERTY(bool lastfmConfigured READ lastfmConfigured NOTIFY featuresChanged)
    Q_PROPERTY(bool lastfmConnected READ lastfmConnected NOTIFY featuresChanged)
    Q_PROPERTY(bool lastfmAuthorizing READ lastfmAuthorizing NOTIFY featuresChanged)
    Q_PROPERTY(QString lastfmUsername READ lastfmUsername NOTIFY featuresChanged)
    Q_PROPERTY(QString lastfmStatus READ lastfmStatus NOTIFY featuresChanged)
    Q_PROPERTY(bool lastfmIsError READ lastfmIsError NOTIFY featuresChanged)
    Q_PROPERTY(int lastfmPendingCount READ lastfmPendingCount NOTIFY featuresChanged)
    Q_PROPERTY(bool lastfmEnabled READ lastfmEnabled NOTIFY featuresChanged)
    Q_PROPERTY(bool lastfmNowPlaying READ lastfmNowPlaying NOTIFY featuresChanged)
    Q_PROPERTY(bool lastfmLoveOnLike READ lastfmLoveOnLike NOTIFY featuresChanged)
    Q_PROPERTY(bool lastfmSkipAi READ lastfmSkipAi NOTIFY featuresChanged)
    Q_PROPERTY(QString lastfmCustomApiKey READ lastfmCustomApiKey NOTIFY featuresChanged)
    Q_PROPERTY(bool lastfmHasCustomSecret READ lastfmHasCustomSecret NOTIFY featuresChanged)
    Q_PROPERTY(bool ynisonEnabled READ ynisonEnabled NOTIFY featuresChanged)
    Q_PROPERTY(bool ynisonConnected READ ynisonConnected NOTIFY featuresChanged)
    Q_PROPERTY(QString ynisonStatus READ ynisonStatus NOTIFY featuresChanged)
    Q_PROPERTY(bool ynisonIsError READ ynisonIsError NOTIFY featuresChanged)
    Q_PROPERTY(QString ynisonDeviceId READ ynisonDeviceId NOTIFY featuresChanged)
    Q_PROPERTY(QString ynisonDeviceName READ ynisonDeviceName NOTIFY featuresChanged)
    Q_PROPERTY(QString ynisonActiveDeviceId READ ynisonActiveDeviceId NOTIFY featuresChanged)
    Q_PROPERTY(bool ynisonIsSelfActive READ ynisonIsSelfActive NOTIFY featuresChanged)
    Q_PROPERTY(QVariantList ynisonDevices READ ynisonDevices NOTIFY featuresChanged)
    Q_PROPERTY(QVariantMap ynisonRemoteTrack READ ynisonRemoteTrack NOTIFY featuresChanged)
    Q_PROPERTY(QString searchSuggestPart READ searchSuggestPart NOTIFY featuresChanged)
    Q_PROPERTY(QVariantList searchSuggestions READ searchSuggestions NOTIFY featuresChanged)
    Q_PROPERTY(QVariantList searchQuickTracks READ searchQuickTracks NOTIFY featuresChanged)
    Q_PROPERTY(QVariantMap searchSuggestBest READ searchSuggestBest NOTIFY featuresChanged)
    Q_PROPERTY(QVariantMap searchBest READ searchBest NOTIFY featuresChanged)
    Q_PROPERTY(QVariantList searchHistory READ searchHistory NOTIFY featuresChanged)
    Q_PROPERTY(bool searchHasMore READ searchHasMore NOTIFY featuresChanged)
    Q_PROPERTY(bool searchLoadingMore READ searchLoadingMore NOTIFY featuresChanged)
    Q_PROPERTY(bool artistTracksHasMore READ artistTracksHasMore NOTIFY featuresChanged)
    Q_PROPERTY(bool artistTracksLoadingMore READ artistTracksLoadingMore NOTIFY featuresChanged)
    Q_PROPERTY(int artistTracksTotal READ artistTracksTotal NOTIFY featuresChanged)

public:
    explicit YMusicBackend(QObject *parent = nullptr);
    ~YMusicBackend() override;
    static YMusicBackend *instance() { return s_instance; }
    int spectrumLevels(float *out, int count) const;

    bool loggedIn() const { return m_loggedIn; }
    bool authReady() const { return m_authReady; }
    bool loginBusy() const { return m_loginBusy; }
    QString loginCode() const { return m_loginCode; }
    QString loginUrl() const { return m_loginUrl; }
    QString userName() const { return m_userName; }
    QString userAvatar() const { return m_userAvatar; }
    bool userHasAvatar() const { return m_userHasAvatar; }
    QString statusMessage() const { return m_statusMessage; }

    int page() const { return m_page; }
    bool canGoBack() const { return m_page == 6; }
    QString listTitle() const { return m_listTitle; }
    QString listCover() const { return m_listCover; }
    QString listSubtitle() const { return m_listSubtitle; }
    bool listLoading() const { return m_listLoading; }
    bool isArtistView() const { return m_isArtistView; }
    QString artistName() const { return m_artistName; }
    QString artistGenres() const { return m_artistGenres; }
    QString artistStats() const { return m_artistStats; }
    QString artistAvatar() const { return m_artistAvatar; }
    bool artistHasAvatar() const { return m_artistHasAvatar; }
    bool canStartArtistWave() const { return m_canStartArtistWave; }

    bool hasTrack() const { return m_hasTrack; }
    QString nowId() const { return m_nowId; }
    QString nowTitle() const { return m_nowTitle; }
    QString nowArtists() const { return m_nowArtists; }
    QVariantList nowArtistLinks() const { return m_nowArtistLinks; }
    QString nowAlbum() const { return m_nowAlbum; }
    QString nowCover() const { return m_nowCover; }
    bool hasCover() const { return m_hasCover; }
    QString durationText() const { return m_durationText; }
    bool nowLiked() const { return m_nowLiked; }
    bool nowHasArtist() const { return m_nowHasArtist; }
    bool nowHasAlbum() const { return m_nowHasAlbum; }
    bool nowIsAi() const { return m_nowIsAi; }

    qreal progress() const { return m_progress; }
    QString positionText() const { return m_positionText; }
    qreal positionSecs() const { return m_positionSecs; }
    qreal durationSecs() const { return m_durationSecs; }

    bool playing() const { return m_playing; }
    bool buffering() const { return m_buffering; }
    qreal volume() const { return m_volume; }
    bool shuffle() const { return m_shuffle; }
    int repeatMode() const { return m_repeatMode; }
    qreal tempo() const { return m_tempo; }
    bool sleepTimerRunning() const { return m_sleepTimerDeadline.isValid(); }
    QDateTime sleepTimerDeadline() const { return m_sleepTimerDeadline; }
    int sleepTimerTotalSecs() const { return m_sleepTimerTotalSecs; }
    QString sleepTimerFade() const { return ymusic::sleepFadeName(m_sleepFade); }
    quint64 trackInstanceId() const { return m_trackInstanceId; }

    TrackModel* tracks() { return &m_trackModel; }
    TrackModel* queue() { return &m_queueModel; }
    CardModel* cards() { return &m_cardModel; }
    TrackModel* history() { return &m_historyModel; }
    QString searchQuery() const { return m_searchQuery; }
    QString searchFilter() const { return m_searchFilter; }
    bool collectionDownloadable() const { return m_collectionDownloadable; }
    QVariantMap batch() const { return m_batch; }
    QVariantMap waveSettings() const { return m_waveSettings; }
    QVariantList pinnedPlaylists() const { return m_pinnedPlaylists; }
    QString activePlaylistKey() const { return m_activePlaylistKey; }
    bool activePlaylistPinned() const { return m_activePlaylistPinned; }
    bool isOwnPlaylist() const { return m_isOwnPlaylist; }
    QString collectionKind() const { return m_collectionKind; }
    bool collectionLiked() const { return m_collectionLiked; }
    QString audioQuality() const { return m_audioQuality; }
    QString downloadQuality() const { return m_downloadQuality; }
    bool normalizeVolume() const { return m_normalizeVolume; }
    QString aiMusicBehavior() const { return m_aiMusicBehavior; }
    bool sloplessEnabled() const { return m_sloplessEnabled; }
    bool yandexAiReduction() const { return m_yandexAiReduction; }
    bool aiStrictTracks() const { return m_aiStrictTracks; }
    bool showAiLabels() const { return m_showAiLabels; }
    bool discordConnected() const { return m_discordConnected; }
    QString discordStatus() const { return m_discordStatus; }
    bool lastfmHasBuiltinKeys() const { return m_lastfmHasBuiltinKeys; }
    bool lastfmConfigured() const { return m_lastfmConfigured; }
    bool lastfmConnected() const { return m_lastfmConnected; }
    bool lastfmAuthorizing() const { return m_lastfmAuthorizing; }
    QString lastfmUsername() const { return m_lastfmUsername; }
    QString lastfmStatus() const { return m_lastfmStatus; }
    bool lastfmIsError() const { return m_lastfmIsError; }
    int lastfmPendingCount() const { return m_lastfmPendingCount; }
    bool lastfmEnabled() const { return m_lastfmEnabled; }
    bool lastfmNowPlaying() const { return m_lastfmNowPlaying; }
    bool lastfmLoveOnLike() const { return m_lastfmLoveOnLike; }
    bool lastfmSkipAi() const { return m_lastfmSkipAi; }
    QString lastfmCustomApiKey() const { return m_lastfmCustomApiKey; }
    bool lastfmHasCustomSecret() const { return m_lastfmHasCustomSecret; }
    bool ynisonEnabled() const { return m_ynisonEnabled; }
    bool ynisonConnected() const { return m_ynisonConnected; }
    QString ynisonStatus() const { return m_ynisonStatus; }
    bool ynisonIsError() const { return m_ynisonIsError; }
    QString ynisonDeviceId() const { return m_ynisonDeviceId; }
    QString ynisonDeviceName() const { return m_ynisonDeviceName; }
    QString ynisonActiveDeviceId() const { return m_ynisonActiveDeviceId; }
    bool ynisonIsSelfActive() const { return m_ynisonIsSelfActive; }
    QVariantList ynisonDevices() const { return m_ynisonDevices; }
    QVariantMap ynisonRemoteTrack() const { return m_ynisonRemoteTrack; }
    QString searchSuggestPart() const { return m_searchSuggestPart; }
    QVariantList searchSuggestions() const { return m_searchSuggestions; }
    QVariantList searchQuickTracks() const { return m_searchQuickTracks; }
    QVariantMap searchSuggestBest() const { return m_searchSuggestBest; }
    QVariantMap searchBest() const { return m_searchBest; }
    QVariantList searchHistory() const { return m_searchHistory; }
    bool searchHasMore() const { return m_searchHasMore; }
    bool searchLoadingMore() const { return m_searchLoadingMore; }
    bool artistTracksHasMore() const { return m_artistTracksHasMore; }
    bool artistTracksLoadingMore() const { return m_artistTracksLoadingMore; }
    int artistTracksTotal() const { return m_artistTracksTotal; }
    Q_INVOKABLE void feature(const QVariantMap &command);

    // Q_INVOKABLE Actions
    Q_INVOKABLE void loginDevice();
    Q_INVOKABLE void loginToken(const QString &token);
    Q_INVOKABLE void cancelLogin();
    Q_INVOKABLE void logout();

    Q_INVOKABLE void loadHome();
    Q_INVOKABLE void loadLikes();
    Q_INVOKABLE void loadDownloads();
    Q_INVOKABLE void loadPlaylistChoices(const QString &id);
    Q_INVOKABLE void addToPlaylist(const QString &id, const QString &kind);
    Q_INVOKABLE void removeDownload(const QString &id);
    Q_INVOKABLE bool isDownloaded(const QString &id) const;
    Q_INVOKABLE void loadPlaylists();
    Q_INVOKABLE void loadAlbums();
    Q_INVOKABLE void loadArtists();
    Q_INVOKABLE void goBack();

    Q_INVOKABLE void startWave();
    Q_INVOKABLE void startArtistWave();
    Q_INVOKABLE void search(const QString &query);

    Q_INVOKABLE void openCard(int index);
    Q_INVOKABLE void openTrackArtist(int index);
    Q_INVOKABLE void openTrackAlbum(int index);
    Q_INVOKABLE void openNowArtist();
    Q_INVOKABLE void openArtist(const QString &artistId);
    Q_INVOKABLE void openNowAlbum();
    Q_INVOKABLE void setDiscordRpcEnabled(bool enabled);
    Q_INVOKABLE void setDiscordRpcConfig(bool enabled, const QString &display, const QString &activityType,
                                         bool showWhenPaused, bool showCover, bool showAlbum,
                                         bool showTimestamps, bool showButton);
    Q_INVOKABLE void setYnisonConfig(bool enabled, const QString &deviceName);
    Q_INVOKABLE void ynisonSelectDevice(const QString &deviceId);
    Q_INVOKABLE void ynisonRemoteToggle();
    Q_INVOKABLE void ynisonRemoteNext();
    Q_INVOKABLE void ynisonRemotePrev();
    Q_INVOKABLE void ynisonRemoteSeek(qint64 positionMs);
    Q_INVOKABLE void ynisonRemoteVolume(const QString &deviceId, qreal volume);
    Q_INVOKABLE void ynisonReconnect();

    Q_INVOKABLE void play(int index);
    Q_INVOKABLE void trackAction(const QString &id, int action);
    Q_INVOKABLE void saveOffline(const QString &id);
    Q_INVOKABLE void downloadTrack(const QString &id, const QUrl &destination);
    Q_INVOKABLE void copyText(const QString &text);
    Q_INVOKABLE QString clipboardText() const;
    Q_INVOKABLE void requestTrackMenu(const QString &id, const QString &title, bool available, qreal x, qreal y) {
        emit trackMenuRequested(id, title, available, x, y);
    }
    Q_INVOKABLE void toggle();
    Q_INVOKABLE void next();
    Q_INVOKABLE void prev();
    Q_INVOKABLE void seek(qreal fraction);
    Q_INVOKABLE void setVolume(qreal vol);
    Q_INVOKABLE void toggleMute();
    Q_INVOKABLE void toggleShuffle();
    Q_INVOKABLE void toggleRepeat();

    Q_INVOKABLE void toggleLike(int index);
    Q_INVOKABLE void toggleNowLike();
    Q_INVOKABLE void dislikeNow();
    Q_INVOKABLE void clearStatus();
    Q_INVOKABLE void setTempo(qreal speed);
    Q_INVOKABLE void startSleepTimer(int seconds, const QString &fadeMode = QStringLiteral("finalSeconds"));
    Q_INVOKABLE void cancelSleepTimer();
    Q_INVOKABLE void saveSession();
    Q_INVOKABLE void hookSubscribe(const QString &point, bool enabled);
    Q_INVOKABLE void hookResponse(quint64 id, const QString &json);

signals:
    void featuresChanged();
    void featureResult(const QVariantMap &result);
    void hookRequestReceived(quint64 id, const QString &point, const QVariant &payload);
    void modWarningReceived(const QString &message);
    void playlistPickerResult(const QString &id, const QString &stage, const QVariantList &playlists, const QString &message);
    void trackMenuRequested(const QString &id, const QString &title, bool available, qreal x, qreal y);
    void authChanged();
    void statusChanged();
    void viewHeaderChanged();
    void nowPlayingChanged();
    void progressChanged();
    void playbackStateChanged();
    void volumeChanged();
    void tempoChanged();
    void sleepTimerChanged();

private:
    void sleepTimerTick();
    void handleEvent(int eventType, const QString &jsonData);
    static void cCallback(int32_t eventType, const char *jsonData, void *userData);

    inline static YMusicBackend *s_instance = nullptr;
    CoreHandle *m_core = nullptr;
    TrackModel m_trackModel;
    TrackModel m_queueModel;
    CardModel m_cardModel;
    TrackModel m_historyModel;
    QString m_searchQuery;
    QString m_searchFilter = "all";
    bool m_collectionDownloadable = false;
    QVariantMap m_batch;
    QVariantMap m_waveSettings;
    QVariantList m_pinnedPlaylists;
    QString m_activePlaylistKey;
    bool m_activePlaylistPinned = false;
    bool m_isOwnPlaylist = false;
    QString m_collectionKind;
    bool m_collectionLiked = false;
    QString m_audioQuality = "hq";
    QString m_downloadQuality = "mp3";
    bool m_normalizeVolume = true;
    QString m_aiMusicBehavior = "skip_if_not_liked";
    bool m_sloplessEnabled = true;
    bool m_yandexAiReduction = false;
    bool m_aiStrictTracks = false;
    bool m_showAiLabels = true;
    bool m_discordConnected = false;
    QString m_discordStatus = QStringLiteral("Ожидание трека");
    bool m_lastfmHasBuiltinKeys = false;
    bool m_lastfmConfigured = false;
    bool m_lastfmConnected = false;
    bool m_lastfmAuthorizing = false;
    QString m_lastfmUsername;
    QString m_lastfmStatus = QStringLiteral("Не подключён");
    bool m_lastfmIsError = false;
    int m_lastfmPendingCount = 0;
    bool m_lastfmEnabled = true;
    bool m_lastfmNowPlaying = true;
    bool m_lastfmLoveOnLike = false;
    bool m_lastfmSkipAi = true;
    QString m_lastfmCustomApiKey;
    bool m_lastfmHasCustomSecret = false;
    bool m_ynisonEnabled = true;
    bool m_ynisonConnected = false;
    QString m_ynisonStatus = QStringLiteral("Отключено");
    bool m_ynisonIsError = false;
    QString m_ynisonDeviceId;
    QString m_ynisonDeviceName = QStringLiteral("ymusic");
    QString m_ynisonActiveDeviceId;
    bool m_ynisonIsSelfActive = false;
    QVariantList m_ynisonDevices;
    QVariantMap m_ynisonRemoteTrack;
    QString m_searchSuggestPart;
    QVariantList m_searchSuggestions;
    QVariantList m_searchQuickTracks;
    QVariantMap m_searchSuggestBest;
    QVariantMap m_searchBest;
    QVariantList m_searchHistory;
    bool m_searchHasMore = false;
    bool m_searchLoadingMore = false;
    bool m_artistTracksHasMore = false;
    bool m_artistTracksLoadingMore = false;
    int m_artistTracksTotal = 0;

    bool m_loggedIn = false;
    bool m_authReady = false;
    bool m_loginBusy = false;
    QString m_loginCode;
    QString m_loginUrl;
    QString m_userName;
    QString m_userAvatar;
    bool m_userHasAvatar = false;
    QString m_statusMessage;

    int m_page = 0;
    int m_previousPage = 0;
    QString m_listTitle;
    QString m_listCover;
    QString m_listSubtitle;
    bool m_listLoading = false;
    bool m_isArtistView = false;
    QString m_artistName;
    QString m_artistGenres;
    QString m_artistStats;
    QString m_artistAvatar;
    bool m_artistHasAvatar = false;
    bool m_canStartArtistWave = false;

    bool m_hasTrack = false;
    QString m_nowId;
    QString m_nowTitle;
    QString m_nowArtists;
    QVariantList m_nowArtistLinks;
    QString m_nowAlbum;
    QString m_nowCover;
    bool m_hasCover = false;
    QString m_durationText = "0:00";
    bool m_nowLiked = false;
    bool m_nowHasArtist = false;
    bool m_nowHasAlbum = false;
    bool m_nowIsAi = false;

    qreal m_progress = 0.0;
    QString m_positionText = "0:00";
    qreal m_positionSecs = 0.0;
    qreal m_durationSecs = 0.0;

    bool m_playing = false;
    bool m_buffering = false;
    qreal m_volume = 0.7;
    bool m_shuffle = false;
    int m_repeatMode = 0;
    qreal m_tempo = 1.0;
    quint64 m_trackInstanceId = 0;

    QTimer m_sleepTimer;
    QDateTime m_sleepTimerDeadline;
    int m_sleepTimerTotalSecs = 0;
    ymusic::SleepFade m_sleepFade = ymusic::SleepFade::None;
    double m_lastSleepFadeGain = 1.0;
};
