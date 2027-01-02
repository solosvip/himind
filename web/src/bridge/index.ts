// 桥模块：网页经外框向后台要东西、听外框说话（docs/adr/0007）。对外只有这一个入口。
export { connectShell } from './lib/connect';
export { binOf, MAX_LIMIT } from './lib/protocol';
export type { ArticleFacts, Binned, Command, Counts, FileFacts, Item, Media, MenuState, NoteFacts, Page, Rect, Stats, VideoFacts } from './lib/protocol';
export type { MediaDetail, MediaFile, TranscriptLine, Uncaptioned, VideoCounts, VideoPart } from './lib/mediaProtocol';
export type { KnowledgeApi } from './lib/knowledge/api';
export type { Direction, DirectionRef, Directions, Entry, EntryGroup, EntryList, EntryRow, EntryUse, Idea, IdeaState } from './lib/knowledge/entry';
export type { Field, Media as KnowledgeMedia, Near, Said, SaidBrief, Sibling, Take } from './lib/knowledge/entry';
export type { AssistantDeed, AssistantGoing, DeedChoice } from './lib/assistantDeeds';
export { linesOf, type AssistantForm, type FormBlock, type FormChoice, type FormChosen, type FormItem, type FormPicks } from './lib/assistantForm';
export type { AssistantApi, AssistantClosed, AssistantDoing, AssistantKeep, AssistantLine, AssistantNote, AssistantPlace } from './lib/assistantProtocol';
export type { AssistantRef } from './lib/assistantRead';
export type { Automatic } from './lib/automatic';
export { renewals } from './lib/renewals';
export type { CheckApi, CheckSheet } from './lib/checkProtocol';
export type {
  EditBatch, EditDone, EditKnown, EditList, EditLooked, EditPlace, EditPrompt, EditQuote, EditRow, EditsApi, EditSpot, EditState, EditSummary,
} from './lib/editProtocol';
export type { Report, ReportBlock, ReportFigure, ReportPoint, ReportsApi, ReportShelf, ReportSource, ReportState, ReportSummary } from './lib/reportProtocol';
export { MAX_REPORT_TITLE } from './lib/reportProtocol';
export type { FindAsk, FoundClaim, FoundEntry, FoundTopic, KnowledgeFound } from './lib/knowledge/find';
export type { ExtractApi } from './lib/knowledge/extractApi';
export { STUDY_SIGN } from './lib/knowledge/study';
export type { StudyAct, StudyMoney, StudyOlder, StudyPick, StudyState } from './lib/knowledge/study';
export type { ExtractDropped, ExtractGrew, ExtractJob, ExtractMade, ExtractMissed } from './lib/knowledge/extract';
export type { ExtractPlan, ExtractState, ExtractTrial, ExtractTried, ExtractTryEntry, Grown, GrownSay } from './lib/knowledge/extract';
export type { ClaimKind, ClaimMark, ClaimMarks, Nearby, Place, Quote, Ref, SourceItem } from './lib/knowledge/parts';
export type { Original, OriginalNote, OriginalPlace, Standing } from './lib/knowledge/original';
export type { LoosePage, Recent, Update, UpdateStep, Waiting, WaitingCell, WaitingStack, WaitingTrunk, WaitingTwin } from './lib/knowledge/records';
export type { KnowledgeBranch, KnowledgeNode, KnowledgeTree, River, TopicBrief, TopicPage, TopicRow, TreeNode, TreeTopic } from './lib/knowledge/tree';
export type { Check, Claim, Facet, Moment, Paragraph, Past, Support, Topic, Uses } from './lib/knowledge/topic';
export type { Changed, DirectionChange, KnowledgeChange } from './lib/knowledge/change';
export type { Note, NoteCard, NoteComment, NoteFileState, NoteImage, NoteLive, NoteOriginal, NoteVideo } from './lib/noteProtocol';
export type {
  AIApi, AuthorApi, PageQuery, Position, Result, SearchFilter, SemanticQuery, SettingsApi, Shell, ShellEvent, TakeFile, TranscribeApi, WindowShell,
} from './lib/shell';
export type { CategoryApi } from './lib/categoryApi';
export type { Adding, AddedFile, AddSummary, LocalKind } from './lib/localFilesProtocol';
export type { MediaCounts, SemanticHit, SemanticLooked, SemanticMedia, SemanticResults, SemanticWhat } from './lib/semanticProtocol';
export { stamp, TRANSCRIBE_ENGINES, TRANSCRIBE_MAX_FIELD, TRANSCRIBE_UNSET } from './lib/transcribeProtocol';
export { BILI_TOOLS_NEED, BILI_TRANSCRIBE_NEED, waitsForTools, type YouTubeToolsStatus } from './lib/youtubeToolsProtocol';
export type {
  Transcript,
  TranscriptSegment,
  TranscriptModels,
  TranscriptTranslation,
  TranscriptTidying,
  TranscribeDraft,
  TranscribeEngine,
  TranscribeQueued,
  TranscribeSettings,
  TranscribeTested,
  TranscribeTrial,
  TranscribeWhen,
} from './lib/transcribeProtocol';
export { AI_FEATURES, AI_LOCAL_STATES, AI_MAX_NAME, AI_MAX_PARALLEL, AI_MAX_PRICE, AI_PARALLEL,
  LOCAL_PICTURES_ID, LOCAL_VECTORS_ID, MAC_PICTURES_ID } from './lib/aiProtocol';
export type { AIDraft, AIDrawn, AIEffort, AIFeature, AILocalState, AILocalTool, AIModel } from './lib/aiProtocol';
export type { AIModelChoice, AIModels, AITested, AITrial, AIUseOptions, DecisionFormat } from './lib/aiProtocol';
export { CHATGPT_ID } from './lib/chatgptProtocol';
export type { ChatGPTStarted, ChatGPTState } from './lib/chatgptProtocol';
export { MODEL_KEYS } from './lib/localProtocol';
export type { Local, LocalModel, LocalProcessed, LocalQueue, ModelAction, ModelKey, QueueChange, QueueMode } from './lib/localProtocol';
export type { ReadingChange } from './lib/readingProtocol';
export type { ProgramKey, Sharing, SharingChange,
  SharingModel, SharingProgram, SharingUsage } from './lib/sharingProtocol';
export type { FilingApi, StuckFilings } from './lib/filingProtocol';
export type { Find, FindApi, FindState, FindWaiting } from './lib/findProtocol';
export { MAX_REASON } from './lib/reasonProtocol';
export type { Reason, ReasonApi, Reasons } from './lib/reasonProtocol';
export { isPaperName, STORAGE_MEDIA } from './lib/settingsProtocol';
export type {
  Downloads, MediaChoice, MediaDownload, MediaSource, PluginStatus, Settings, SettingsChange, Storage, StorageMedia, StoragePart, WechatLook,
} from './lib/settingsProtocol';
export type { PictureWords } from './lib/pictureWords';
export type { Article, Block, Comment, Detail, DetailMedium, DetailVideo, Post, Translation, VideoQuality } from './lib/detailProtocol';
export { isWechatVideoId } from './lib/wechatVideoProtocol';
export type { WechatVideo } from './lib/wechatVideoProtocol';
export type { DetailBackup } from './lib/detailBackup';
export { TRANSLATE_MAIN, translateComments, type AutoTranslate, type AutoTranslateAction, type AutoTranslateApi } from './lib/translateProtocol';
export { translatedPercent, type TranslationProgress } from './lib/translationProgress';
export type { Filter, Mark, Tallies, Tally } from './lib/markProtocol';
export { categorySet, MAX_NAME, MAX_NOTE } from './lib/categoryProtocol';
export type { Category, CategoryTally, ShelvedCategory } from './lib/categoryProtocol';
export type { Author, Profile } from './lib/authorProtocol';
export { MAX_COMMENTS } from './lib/commentProtocol';
export type { CommentPick } from './lib/commentProtocol';
export type { PurgePick, Undoable, Undone } from './lib/trashProtocol';
export type { ArticleVideo, IntroState, SavedArticle } from './lib/articleProtocol';
export { INTRO_PARTS } from './lib/projectIntro';
export type { IntroPart, ProjectIntro } from './lib/projectIntro';
export type { ContentPath } from './lib/pathProtocol';
export type { ImageFormat } from './lib/saveProtocol';
export type { BotState, InboxState, PhoneApi, PhoneInbox, TelegramBot, WaitingFetch, WaitingLink } from './lib/phoneProtocol';
export { BOT_FATHER, botLink } from './lib/phoneProtocol';
export { GITHUB_PROFILE_SETTINGS, NEW_STARS_KEY } from './lib/starsProtocol';
export type { GitHubStars, StarLogEntry, StarsTrouble } from './lib/starsProtocol';
export type { HiGitHubImport, HiGitHubLook } from './lib/higithubProtocol';
export type { IntroEdit, IntrosAction, ProjectIntros, ProjectIntrosApi } from './lib/introsProtocol';
export { MAX_PROMPT_TITLE, PROMPT_KINDS } from './lib/promptsProtocol';
export type {
  ComingPrompts, Gathering, Prompt, PromptCategory, PromptChinese, PromptKind, PromptList, PromptMedium, PromptsApi, PromptSegment, Span,
} from './lib/promptsProtocol';
export type { PictureChoice, PictureTile, PromptPictures } from './lib/promptPicturesProtocol';
export { REWORK_SAMPLES } from './lib/reworkProtocol';
export type { ProjectRework, ReworkAct, ReworkMode, ReworkRun, ReworkSample } from './lib/reworkProtocol';
export type { HomeFacts, ProjectHomeApi } from './lib/projectHomeProtocol';
export { MAX_TAG_NAME, MAX_TAG_NOTE } from './lib/projectTagsProtocol';
export type { ProjectTag, ProjectTags, ProjectTagsApi, TagChange, TagProposal, TagsChanged } from './lib/projectTagsProtocol';
export type { CoverPrompt, CoverQuote, ProjectCoverChoice, ProjectCoversApi, Redraw, RedrawEntry, Redraws } from './lib/coversProtocol';
export { BACKUP_FOLDER, DRILL_FILES, EVERY_HOURS, MAX_DEST_NAME, MAX_PASSWORD, MIN_PASSWORD, REMOTE_FOLDER, STANDARD_SCHEDULE } from './lib/backupProtocol';
export type {
  Backup,
  BackupApi,
  BackupDestination,
  BackupDrill,
  BackupOther,
  BackupResult,
  BackupRunning,
  BackupSchedule,
  BackupTested,
  BackupVersion,
  BucketFields,
  DestinationKind,
  MacChoice,
  RemoteFields,
  ServerFields,
} from './lib/backupProtocol';
export { MAC_EXTRA_TITLES } from './lib/macsProtocol';
export type { MacExtra } from './lib/macsProtocol';
export { RESTORING } from './lib/restoreProtocol';
export type { Restore, RestoreApi, RestoreChecked, RestoreFrom, RestoreMac, RestorePhase } from './lib/restoreProtocol';
export { TIDY_CHOICES, TIDY_KINDS, TIDY_REGRET_DAYS } from './lib/tidyProtocol';
export type { TidyApi, TidyChoice, TidyCounts, TidyDecision, TidyItem, TidyKind } from './lib/tidyProtocol';
export type { ImportApi, ImportPhase, OldTweetsImport } from './lib/importProtocol';
export type { LibraryOffer } from './lib/protocol';
export type { SetupApi } from './lib/setupApi';
export { localOriginal, photoSrc } from './lib/localPhoto';
export type {
  ExportApi,
  ExportFormat,
  ExportPhase,
  ExportPlace,
  ExportPurpose,
  ExportState,
  ExportStep,
  ExportVideo,
  ItemExportFormat,
  PlaceAsk,
} from './lib/exportProtocol';
export type { StartApi, StartKey, StartState } from './lib/startProtocol';
export {
  STATS_DAYS, type LibraryStats, type Periods, type StatsAI, type StatsApi, type StatsKnowledge, type StatsMedia, type StatsService,
} from './lib/statsProtocol';
export type { Backfill, BackfillApi, BackfillPhase, BackfillPlan, LocalMedia } from './lib/backfillProtocol';
export type { FileCounts, FileTarget, MediaFiles, MediaFilesApi, RemovedFiles } from './lib/mediaFilesProtocol';
