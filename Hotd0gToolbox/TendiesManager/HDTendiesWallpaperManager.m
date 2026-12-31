#import "HDTendiesWallpaperManager.h"
#import "HDZipUnpacker.h"
#import "Hotd0gExploitShim.h"
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/message.h>

static NSString * const kHDTendiesErrorDomain = @"com.hotd0gtoolbox.tendies";
static NSString * const kHDPosterBoardBundleID = @"com.apple.PosterBoard";
static NSString * const kHDSavedContainerOverrideKey = @"com.hotd0gtoolbox.tendies.posterboard.override";
static NSString * const kHDDefaultStorageSubpath =
    @"Library/Application Support/PRBPosterExtensionDataStore/61/Extensions/com.apple.WallpaperKit.CollectionsPoster/descriptors";

typedef NS_ENUM(NSInteger, HDTendiesGrantRouteValue) {
    HDTendiesGrantRouteBookmark = 0,
    HDTendiesGrantRouteFileID = 1,
    HDTendiesGrantRoutePhotosProvider = 2,
};

typedef NS_ENUM(NSInteger, HDTendiesErrorCode) {
    HDTendiesErrorInvalidFile = 1001,
    HDTendiesErrorEmptyFile = 1002,
    HDTendiesErrorContainerNotFound = 1003,
    HDTendiesErrorGrantFail = 1004,
    HDTendiesErrorWriteFail = 1005,
};

@implementation HDTendiesBackupEntry
@end

@interface HDTendiesWallpaperManager () {
    dispatch_queue_t _workQueue; 
}

@property (nonatomic, strong) dispatch_queue_t workQueue;

- (void)emitLevel:(NSString *)level format:(NSString *)format, ... NS_FORMAT_FUNCTION(2, 3);
- (NSError *)errorWithCode:(HDTendiesErrorCode)code description:(NSString *)description;
- (BOOL)acquireWritableGrantForPath:(NSString *)path forceBypassCache:(BOOL)forceBypassCache;
- (BOOL)copyTendiesPayloadFromDirectory:(NSString *)sourceDir
                           toTargetPath:(NSString *)targetPath
                                  error:(NSError * _Nullable * _Nullable)outError;
- (BOOL)performRespringWithError:(NSError * _Nullable * _Nullable)outError;
- (BOOL)replaceTargetDirectory:(NSString *)targetPath
           withSnapshotDirectory:(NSString *)snapshotPath
                             error:(NSError * _Nullable * _Nullable)outError;

- (nullable NSString *)resolvePRBStoreDirectoryInContainer:(NSString *)containerPath;

@end


@interface HDLSWorkspaceStub : NSObject
+ (id)defaultWorkspace;
- (NSArray *)applicationsAvailableForOpeningURL:(NSURL *)url;
@end

@interface HDFBSServiceStub : NSObject
+ (id)sharedService;
@end


@implementation HDTendiesWallpaperManager

+ (instancetype)sharedManager {
    static HDTendiesWallpaperManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _workQueue = dispatch_queue_create("com.hotd0gtoolbox.tendies.queue", DISPATCH_QUEUE_SERIAL);
        _wallpaperStorageSubpath = kHDDefaultStorageSubpath;

        NSString *savedOverride = [[NSUserDefaults standardUserDefaults] stringForKey:kHDSavedContainerOverrideKey];
        if (savedOverride.length > 0) {
            _posterBoardContainerPath = [savedOverride copy];
        }
    }
    return self;
}

#pragma mark - Manual Container Override

- (void)setManualContainerPathOrUUID:(NSString *)pathOrUUID {
    NSString *trimmed = [pathOrUUID stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return;

    NSString *resolvedPath = trimmed;
    if (![trimmed hasPrefix:@"/"]) {
        resolvedPath = [@"/private/var/mobile/Containers/Data/Application" stringByAppendingPathComponent:trimmed];
    }

    self.posterBoardContainerPath = resolvedPath;
    self.targetDirectory = nil;
    [[NSUserDefaults standardUserDefaults] setObject:resolvedPath forKey:kHDSavedContainerOverrideKey];
    [self emitLevel:@"INFO" format:@"[Tendies] Задан ручной контейнер PosterBoard: %@", resolvedPath];
}

- (void)clearManualContainerOverride {
    self.posterBoardContainerPath = nil;
    self.targetDirectory = nil;
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:kHDSavedContainerOverrideKey];
    [self emitLevel:@"INFO" format:@"[Tendies] Ручной путь/UUID PosterBoard сброшен"];
}

#pragma mark - PosterBoard Container Resolution

- (nullable NSString *)resolvePRBStoreDirectoryInContainer:(NSString *)container {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *subpath = self.wallpaperStorageSubpath.length > 0 ? self.wallpaperStorageSubpath : kHDDefaultStorageSubpath;
    NSString *preferred = [container stringByAppendingPathComponent:subpath];
    if ([fm fileExistsAtPath:preferred]) {
        return preferred;
    }

    NSString *storeRoot = [container stringByAppendingPathComponent:@"Library/Application Support/PRBPosterExtensionDataStore"];
    NSArray<NSString *> *items = [fm contentsOfDirectoryAtPath:storeRoot error:nil];
    for (NSString *item in items) {
        NSString *candidate = [storeRoot stringByAppendingPathComponent:
                               [item stringByAppendingPathComponent:@"Extensions/com.apple.WallpaperKit.CollectionsPoster/descriptors"]];
        BOOL isDir = NO;
        if ([fm fileExistsAtPath:candidate isDirectory:&isDir] && isDir) {
            [self emitLevel:@"INFO" format:@"[Tendies] Найден PRB индекс: %@", item];
            return candidate;
        }
    }
    return preferred;
}

- (nullable NSString *)discoverPosterBoardContainerWithoutMetadata {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *roots = @[
        @"/private/var/mobile/Containers/Data/Application",
        @"/var/mobile/Containers/Data/Application"
    ];

    for (NSString *root in roots) {
        NSArray<NSString *> *entries = [fm contentsOfDirectoryAtPath:root error:nil];
        for (NSString *entry in entries) {
            NSString *container = [root stringByAppendingPathComponent:entry];
            NSString *storeRoot = [container stringByAppendingPathComponent:@"Library/Application Support/PRBPosterExtensionDataStore"];
            BOOL isDir = NO;
            if (![fm fileExistsAtPath:storeRoot isDirectory:&isDir] || !isDir) {
                continue;
            }

            NSString *direct = [self resolvePRBStoreDirectoryInContainer:container];
            if (direct.length > 0 && [fm fileExistsAtPath:direct.stringByDeletingLastPathComponent]) {
                [self emitLevel:@"INFO" format:@"[Tendies] Найден PosterBoard по структуре PRBStore: %@", container];
                return container;
            }
        }
    }

    return nil;
}

- (nullable NSString *)discoverPosterBoardContainerPath {
    NSFileManager *fm = [NSFileManager defaultManager];

    // 1. Ручной override из памяти или UserDefaults
    NSString *saved = self.posterBoardContainerPath ?: [[NSUserDefaults standardUserDefaults] stringForKey:kHDSavedContainerOverrideKey];
    if (saved.length > 0) {
        BOOL exists = [fm fileExistsAtPath:saved];
        if (!exists && [saved hasPrefix:@"/private/"]) {
            NSString *alt = [saved stringByReplacingCharactersInRange:NSMakeRange(0, 8) withString:@""];
            if ([fm fileExistsAtPath:alt]) {
                saved = alt;
                exists = YES;
            }
        }
        if (exists) {
            [self emitLevel:@"INFO" format:@"[Tendies] Используется сохранённый контейнер: %@", saved];
            return saved;
        }
    }

    // 2. Поиск по структуре PRBPosterExtensionDataStore (без metadata.plist, обходит EPERM на iOS 27)
    NSString *byStructure = [self discoverPosterBoardContainerWithoutMetadata];
    if (byStructure.length > 0) {
        return byStructure;
    }

    // 3. Сканирование metadata.plist по стандартным корням контейнеров (fallback)
    NSArray<NSString *> *roots = @[
        @"/private/var/mobile/Containers/Data/Application",
        @"/var/mobile/Containers/Data/Application",
        @"/private/var/mobile/Containers/Shared/AppGroup",
        @"/private/var/mobile/Containers/Data/PluginKitPlugin"
    ];

    for (NSString *root in roots) {
        NSArray<NSString *> *entries = [fm contentsOfDirectoryAtPath:root error:nil];
        for (NSString *entry in entries) {
            NSString *containerPath = [root stringByAppendingPathComponent:entry];
            NSString *metaPath = [containerPath stringByAppendingPathComponent:@".com.apple.mobile_container_manager.metadata.plist"];
            NSDictionary *meta = [NSDictionary dictionaryWithContentsOfFile:metaPath];
            NSString *identifier = meta[@"MCMMetadataIdentifier"] ?: meta[@"XCContainerIdentifier"];
            if ([identifier isEqualToString:kHDPosterBoardBundleID]) {
                [self emitLevel:@"INFO" format:@"[Tendies] Найден через metadata.plist: %@", containerPath];
                return containerPath;
            }
        }
    }

    // 4. Fallback через LSApplicationWorkspace (если доступно)
    Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
    id workspace = [workspaceClass respondsToSelector:@selector(defaultWorkspace)]
        ? [workspaceClass performSelector:@selector(defaultWorkspace)] : nil;
    if (workspace && [workspace respondsToSelector:@selector(applicationsAvailableForOpeningURL:)]) {
        [self emitLevel:@"WARN" format:@"[Tendies] LSApplicationWorkspace недоступен или пуст"];
    }

    return nil;
}

- (nullable NSString *)resolvePosterBoardStorageDirectory {
    if (self.targetDirectory.length > 0) {
        return self.targetDirectory;
    }

    NSString *container = self.posterBoardContainerPath;
    if (container.length == 0) {
        container = [self discoverPosterBoardContainerPath];
        if (container.length > 0) {
            self.posterBoardContainerPath = container;
            [self emitLevel:@"INFO" format:@"[Tendies] Найден контейнер PosterBoard: %@", container];
        }
    }

    if (container.length == 0) {
        return nil;
    }

    return [self resolvePRBStoreDirectoryInContainer:container];
}

#pragma mark - Validation

- (BOOL)validateTendiesPackageAtURL:(NSURL *)fileURL
                              error:(NSError * _Nullable * _Nullable)error {
    if (!fileURL || !fileURL.isFileURL) {
        if (error) {
            *error = [self errorWithCode:HDTendiesErrorInvalidFile description:@"Некорректный путь к файлу .tendies."];
        }
        return NO;
    }

    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL isDir = NO;
    if (![fm fileExistsAtPath:fileURL.path isDirectory:&isDir] || isDir) {
        if (error) {
            *error = [self errorWithCode:HDTendiesErrorInvalidFile description:@"Файл .tendies не найден."];
        }
        return NO;
    }

    if (![fileURL.pathExtension.lowercaseString isEqualToString:@"tendies"]) {
        if (error) {
            *error = [self errorWithCode:HDTendiesErrorInvalidFile description:@"Ожидается расширение .tendies."];
        }
        return NO;
    }

    NSDictionary *attrs = [fm attributesOfItemAtPath:fileURL.path error:error];
    unsigned long long fileSize = [attrs[NSFileSize] unsignedLongLongValue];
    if (fileSize == 0) {
        if (error) {
            *error = [self errorWithCode:HDTendiesErrorEmptyFile description:@"Файл .tendies пуст (0 байт)."];
        }
        return NO;
    }

    NSFileHandle *handle = [NSFileHandle fileHandleForReadingAtPath:fileURL.path];
    NSData *header = [handle readDataOfLength:4];
    [handle closeFile];

    if (header.length < 4) {
        if (error) {
            *error = [self errorWithCode:HDTendiesErrorInvalidFile description:@"Не удалось прочитать заголовок пакета."];
        }
        return NO;
    }

    const uint8_t *bytes = header.bytes;
    BOOL isZipMagic = (bytes[0] == 0x50 && bytes[1] == 0x4B &&
                       ((bytes[2] == 0x03 && bytes[3] == 0x04) ||
                        (bytes[2] == 0x05 && bytes[3] == 0x06)));
    if (!isZipMagic) {
        if (error) {
            *error = [self errorWithCode:HDTendiesErrorInvalidFile description:@"Заголовок не соответствует ZIP/.tendies."];
        }
        return NO;
    }
    return YES;
}

#pragma mark - Unpack

- (BOOL)extractZipArchiveAtPath:(NSString *)zipPath
                    toDirectory:(NSString *)destDir
                          error:(NSError **)outError {
    return [HDZipUnpacker unzipFileAtPath:zipPath
                              toDirectory:destDir
                            maxTotalBytes:256ULL * 1024ULL * 1024ULL
                                    error:outError];
}

#pragma mark - Preparation

- (nullable NSString *)prepareTendiesPackageAtURL:(NSURL *)packageURL
                                   tempRootOut:(NSString * _Nullable * _Nullable)tempRootOut
                                         error:(NSError * _Nullable * _Nullable)outError {
    if (tempRootOut) {
        *tempRootOut = nil;
    }
    if (!packageURL || packageURL.path.length == 0) {
        if (outError) {
            *outError = [self errorWithCode:HDTendiesErrorInvalidFile
                                description:@"Пустой путь к пакету .tendies"];
        }
        return nil;
    }

    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL isDir = NO;
    if (![fm fileExistsAtPath:packageURL.path isDirectory:&isDir]) {
        if (outError) {
            *outError = [self errorWithCode:HDTendiesErrorInvalidFile
                                description:@"Пакет .tendies не найден"];
        }
        return nil;
    }

    // Если пакет уже распакован в папку — используем напрямую
    if (isDir) {
        return packageURL.path;
    }

    NSString *extractRoot = [[NSTemporaryDirectory()
        stringByAppendingPathComponent:@"tendies_unpack"]
        stringByAppendingPathComponent:[NSUUID UUID].UUIDString];

    NSError *zipError = nil;
    BOOL unpacked = [HDZipUnpacker unzipFileAtPath:packageURL.path
                                       toDirectory:extractRoot
                                     maxTotalBytes:256ULL * 1024ULL * 1024ULL
                                             error:&zipError];
    if (!unpacked) {
        [fm removeItemAtPath:extractRoot error:nil];
        [self emitLevel:@"WARN" format:@"[Tendies][Unpack] ZIP не распакован: %@",
         zipError.localizedDescription ?: @"unknown"];
        if (outError) {
            *outError = zipError;
        }
        return nil;
    }

    if (tempRootOut) {
        *tempRootOut = extractRoot;
    }

    NSArray<NSString *> *rawEntries = [fm contentsOfDirectoryAtPath:extractRoot error:nil];
    NSArray<NSString *> *entries = [rawEntries filteredArrayUsingPredicate:
        [NSPredicate predicateWithFormat:@"NOT (SELF IN %@)", @[@".DS_Store", @"__MACOSX"]]];

    // Если внутри архива одна папка-обёртка (кроме Store/descriptors, которые могут нести контекст), опускаемся в неё
    if (entries.count == 1) {
        NSString *onlyName = entries.firstObject;
        NSString *onlyItem = [extractRoot stringByAppendingPathComponent:onlyName];
        BOOL subIsDir = NO;
        if ([fm fileExistsAtPath:onlyItem isDirectory:&subIsDir] && subIsDir) {
            return onlyItem;
        }
    }
    return extractRoot;
}

#pragma mark - Apply

- (void)applyTendiesPackageAtURL:(NSURL *)fileURL
                    createBackup:(BOOL)createBackup
                forceBypassCache:(BOOL)forceBypassCache
                      completion:(HDTendiesApplyCompletion)completion {
    dispatch_queue_t queue = self.workQueue ?: dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0);
    dispatch_async(queue, ^{
        NSError *error = nil;
        BOOL ok = NO;

        if (createBackup) {
            NSError *backupError = nil;
            if (![self createBackupBeforeApplyingWithError:&backupError]) {
                [self emitLevel:@"WARN" format:@"[Tendies][Backup] Не удалось создать бэкап: %@",
                 backupError.localizedDescription ?: @"unknown"];
            }
        }

        ok = [self applyTendiesPackageAtURL:fileURL
                          forceBypassCache:forceBypassCache
                             respringAfter:NO
                                     error:&error];

        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(ok, error.localizedDescription);
            });
        }
    });
}

- (BOOL)copyTendiesPayloadFromDirectory:(NSString *)sourceDir
                           toTargetPath:(NSString *)targetPath
                                  error:(NSError * _Nullable * _Nullable)outError {
    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL isDir = NO;
    if (sourceDir.length == 0 || ![fm fileExistsAtPath:sourceDir isDirectory:&isDir] || !isDir) {
        if (outError) {
            *outError = [self errorWithCode:HDTendiesErrorInvalidFile
                                description:@"Распакованная директория .tendies не найдена"];
        }
        return NO;
    }

    if (targetPath.length == 0) {
        if (outError) {
            *outError = [self errorWithCode:HDTendiesErrorInvalidFile
                                description:@"Не задан целевой каталог PosterBoard"];
        }
        return NO;
    }

    NSString *effectiveSourceDir = sourceDir;
    NSString *effectiveTargetPath = targetPath;

    NSArray<NSString *> *rawItems = [fm contentsOfDirectoryAtPath:effectiveSourceDir error:outError];
    if (!rawItems) {
        return NO;
    }

    NSPredicate *filter = [NSPredicate predicateWithFormat:@"NOT (SELF IN %@)", @[@".DS_Store", @"__MACOSX"]];
    NSArray<NSString *> *payloadItems = [rawItems filteredArrayUsingPredicate:filter];

    // Убираем дубликат descriptors/descriptors, если целевой путь уже указывает на descriptors
    if (payloadItems.count == 1 &&
        [[payloadItems.firstObject lowercaseString] isEqualToString:@"descriptors"] &&
        [[effectiveTargetPath.lastPathComponent lowercaseString] isEqualToString:@"descriptors"]) {
        NSString *nested = [effectiveSourceDir stringByAppendingPathComponent:payloadItems.firstObject];
        BOOL isNestedDir = NO;
        if ([fm fileExistsAtPath:nested isDirectory:&isNestedDir] && isNestedDir) {
            NSArray<NSString *> *nestedRaw = [fm contentsOfDirectoryAtPath:nested error:outError];
            if (!nestedRaw) {
                return NO;
            }
            effectiveSourceDir = nested;
            payloadItems = [nestedRaw filteredArrayUsingPredicate:filter];
            [self emitLevel:@"INFO" format:@"[Tendies][Copy] Снят дубликат descriptors -> %@", effectiveSourceDir];
        }
    }

    if (![fm createDirectoryAtPath:effectiveTargetPath withIntermediateDirectories:YES attributes:nil error:outError]) {
        return NO;
    }

    for (NSString *item in payloadItems) {
        NSString *srcItem = [effectiveSourceDir stringByAppendingPathComponent:item];
        NSString *dstItem = [effectiveTargetPath stringByAppendingPathComponent:item];

        NSDictionary<NSFileAttributeKey, id> *attrs = [fm attributesOfItemAtPath:srcItem error:nil];
        if ([attrs[NSFileType] isEqualToString:NSFileTypeSymbolicLink]) {
            [self emitLevel:@"WARN" format:@"[Tendies][Copy] Пропущен symlink: %@", item];
            continue;
        }

        NSError *opError = nil;
        if ([fm fileExistsAtPath:dstItem]) {
            if (![fm removeItemAtPath:dstItem error:&opError]) {
                [self emitLevel:@"WARN" format:@"[Tendies][Copy] Не удалось удалить старый %@: %@",
                 item, opError.localizedDescription ?: @"unknown"];
                if (outError) *outError = opError;
                return NO;
            }
        }

        if (![fm copyItemAtPath:srcItem toPath:dstItem error:&opError]) {
            [self emitLevel:@"WARN" format:@"[Tendies][Copy] Ошибка копирования %@: %@",
             item, opError.localizedDescription ?: @"unknown"];
            if (outError) *outError = opError;
            return NO;
        }
    }

    [self emitLevel:@"INFO" format:@"[Tendies][Copy] Скопировано элементов: %lu -> %@",
     (unsigned long)payloadItems.count, effectiveTargetPath];
    return YES;
}

- (BOOL)applyTendiesPackageAtURL:(NSURL *)packageURL
                forceBypassCache:(BOOL)forceBypassCache
                 respringAfter:(BOOL)respringAfter
                           error:(NSError * _Nullable * _Nullable)outError {
    NSString *tempRoot = nil;
    NSString *preparedDir = [self prepareTendiesPackageAtURL:packageURL
                                                tempRootOut:&tempRoot
                                                      error:outError];
    if (!preparedDir) {
        return NO;
    }

    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL applied = NO;

    @try {
        NSString *storeDir = [self resolvePRBStoreDirectoryInContainer:self.posterBoardContainerPath];
        NSString *targetPath = storeDir.length > 0 ? storeDir : self.posterBoardContainerPath;
        if (targetPath.length == 0) {
            if (outError) {
                *outError = [NSError errorWithDomain:@"HDTendiesErrorDomain"
                                               code:404
                                           userInfo:@{NSLocalizedDescriptionKey: @"Контейнер PosterBoard не найден"}];
            }
            return NO;
        }

        if (![self acquireWritableGrantForPath:targetPath forceBypassCache:forceBypassCache]) {
            if (outError) {
                *outError = [NSError errorWithDomain:@"HDTendiesErrorDomain"
                                               code:1
                                           userInfo:@{NSLocalizedDescriptionKey: @"Нет W:1 доступа к контейнеру PosterBoard"}];
            }
            return NO;
        }

        applied = [self copyTendiesPayloadFromDirectory:preparedDir
                                          toTargetPath:targetPath
                                                 error:outError];
        if (!applied) {
            return NO;
        }

        if (respringAfter) {
            NSError *respringError = nil;
            if (![self performRespringWithError:&respringError]) {
                [self emitLevel:@"WARN" format:@"[Tendies][Apply] Запись OK, но респринг не сработал: %@",
                 respringError.localizedDescription];
            }
        }
        return YES;
    }
    @finally {
        if (tempRoot.length > 0) {
            [fm removeItemAtPath:tempRoot error:nil];
        }
    }
}

#pragma mark - Backups & Restore

- (NSString *)backupsDirectoryPath {
    NSString *docsDir = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [docsDir stringByAppendingPathComponent:@"Backups/Tendies"];
}

- (NSArray<HDTendiesBackupEntry *> *)availableBackups {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = [self backupsDirectoryPath];
    NSArray<NSString *> *items = [fm contentsOfDirectoryAtPath:dir error:nil];
    if (!items.count) return @[];

    NSMutableArray<HDTendiesBackupEntry *> *entries = [NSMutableArray array];
    for (NSString *name in items) {
        if (![name hasSuffix:@".meta.plist"]) continue;
        NSString *metaPath = [dir stringByAppendingPathComponent:name];
        NSDictionary *meta = [NSDictionary dictionaryWithContentsOfFile:metaPath];
        NSString *originalPath = meta[@"originalPath"];
        NSString *backupPath = meta[@"backupPath"];
        if (!originalPath.length || !backupPath.length || ![fm fileExistsAtPath:backupPath]) continue;

        HDTendiesBackupEntry *entry = [HDTendiesBackupEntry new];
        entry.originalPath = originalPath;
        entry.backupPath = backupPath;
        entry.metaPath = metaPath;
        entry.timestamp = meta[@"createdAt"] ?: @"";
        [entries addObject:entry];
    }

    [entries sortUsingComparator:^NSComparisonResult(HDTendiesBackupEntry *a, HDTendiesBackupEntry *b) {
        return [b.timestamp compare:a.timestamp];
    }];
    return entries;
}

- (void)restoreBackupEntry:(HDTendiesBackupEntry *)entry
          forceBypassCache:(BOOL)forceBypassCache
                completion:(HDTendiesApplyCompletion)completion {
    dispatch_queue_t queue = self.workQueue ?: dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0);
    dispatch_async(queue, ^{
        NSError *error = nil;
        BOOL ok = NO;

        NSString *snapshotPath = [entry valueForKey:@"path"];
        if (![snapshotPath isKindOfClass:[NSString class]] || snapshotPath.length == 0) {
            snapshotPath = [entry valueForKey:@"snapshotPath"];
        }

        NSString *targetPath = self.posterBoardContainerPath;
        NSFileManager *fm = [NSFileManager defaultManager];
        BOOL isDir = NO;

        if (![snapshotPath isKindOfClass:[NSString class]] ||
            ![fm fileExistsAtPath:snapshotPath isDirectory:&isDir] || !isDir) {
            error = [self errorWithCode:HDTendiesErrorInvalidFile
                            description:@"Снапшот бэкапа не найден"];
        } else if (targetPath.length == 0) {
            error = [self errorWithCode:HDTendiesErrorInvalidFile
                            description:@"Путь к контейнеру PosterBoard не задан"];
        } else if (![self acquireWritableGrantForPath:targetPath forceBypassCache:forceBypassCache]) {
            error = [self errorWithCode:HDTendiesErrorInvalidFile
                            description:@"Нет доступа на запись в контейнер PosterBoard"];
        } else {
            ok = [self replaceTargetDirectory:targetPath
                        withSnapshotDirectory:snapshotPath
                                        error:&error];
            if (ok) {
                [self emitLevel:@"INFO" format:@"[Tendies][Restore] Восстановлено из %@", snapshotPath];
            } else {
                [self emitLevel:@"WARN" format:@"[Tendies][Restore] Ошибка отката: %@",
                 error.localizedDescription ?: @"unknown"];
            }
        }

        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(ok, error.localizedDescription);
            });
        }
    });
}

- (BOOL)replaceTargetDirectory:(NSString *)targetPath
           withSnapshotDirectory:(NSString *)snapshotPath
                             error:(NSError * _Nullable * _Nullable)outError {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *stagingPath = [[NSTemporaryDirectory()
        stringByAppendingPathComponent:@"tendies_restore"]
        stringByAppendingPathComponent:[NSUUID UUID].UUIDString];

    NSError *stageError = nil;
    if (![fm createDirectoryAtPath:stagingPath.stringByDeletingLastPathComponent
       withIntermediateDirectories:YES
                        attributes:nil
                             error:&stageError]) {
        if (outError) *outError = stageError;
        return NO;
    }

    if (![fm copyItemAtPath:snapshotPath toPath:stagingPath error:&stageError]) {
        [fm removeItemAtPath:stagingPath error:nil];
        if (outError) *outError = stageError;
        return NO;
    }

    NSError *ioError = nil;
    BOOL targetExists = [fm fileExistsAtPath:targetPath];
    if (targetExists && ![fm removeItemAtPath:targetPath error:&ioError]) {
        [fm removeItemAtPath:stagingPath error:nil];
        if (outError) *outError = ioError;
        return NO;
    }

    if (![fm moveItemAtPath:stagingPath toPath:targetPath error:&ioError]) {
        [fm removeItemAtPath:stagingPath error:nil];
        if (outError) *outError = ioError;
        return NO;
    }

    return YES;
}


- (nullable NSString *)saveBackupToDocumentsForOriginalPath:(NSString *)originalPath
                                                      error:(NSError * _Nullable * _Nullable)error {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *backupsDir = [self backupsDirectoryPath];
    if (![fm createDirectoryAtPath:backupsDir withIntermediateDirectories:YES attributes:nil error:error]) {
        return nil;
    }

    NSString *timestamp = [NSString stringWithFormat:@"%.0f", [NSDate date].timeIntervalSince1970];
    NSString *backupPath = [backupsDir stringByAppendingPathComponent:
                            [NSString stringWithFormat:@"%@_%@", timestamp, originalPath.lastPathComponent]];

    if (![fm copyItemAtPath:originalPath toPath:backupPath error:error]) {
        return nil;
    }

    NSDictionary *meta = @{
        @"originalPath": originalPath,
        @"backupPath": backupPath,
        @"createdAt": timestamp
    };
    [meta writeToFile:[backupPath stringByAppendingPathExtension:@"meta.plist"] atomically:YES];
    return backupPath;
}

- (BOOL)createBackupBeforeApplyingWithError:(NSError * _Nullable * _Nullable)outError {
    NSString *sourcePath = self.posterBoardContainerPath;
    if (sourcePath.length == 0) {
        if (outError) {
            *outError = [self errorWithCode:HDTendiesErrorInvalidFile
                                description:@"Путь к контейнеру PosterBoard не задан"];
        }
        return NO;
    }

    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL isDir = NO;
    if (![fm fileExistsAtPath:sourcePath isDirectory:&isDir] || !isDir) {
        if (outError) {
            *outError = [self errorWithCode:HDTendiesErrorInvalidFile
                                description:@"Каталог PosterBoard для бэкапа не найден"];
        }
        return NO;
    }

    NSString *backupsRoot = [self backupsDirectoryPath];
    if (backupsRoot.length == 0) {
        if (outError) {
            *outError = [self errorWithCode:HDTendiesErrorInvalidFile
                                description:@"Не задан каталог бэкапов"];
        }
        return NO;
    }

    if (![fm createDirectoryAtPath:backupsRoot withIntermediateDirectories:YES attributes:nil error:outError]) {
        return NO;
    }

    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.dateFormat = @"yyyyMMdd-HHmmss";
    NSString *stamp = [formatter stringFromDate:[NSDate date]];
    NSString *backupName = [NSString stringWithFormat:@"tendies-backup-%@-%@.snapshot",
                            stamp,
                            [[[NSUUID UUID] UUIDString] substringToIndex:6]];
    NSString *backupPath = [backupsRoot stringByAppendingPathComponent:backupName];

    NSError *copyError = nil;
    BOOL copied = [fm copyItemAtPath:sourcePath toPath:backupPath error:&copyError];
    if (!copied) {
        [fm removeItemAtPath:backupPath error:nil];
        [self emitLevel:@"WARN" format:@"[Tendies][Backup] Снапшот не удался (%@ -> %@): %@",
         sourcePath, backupPath, copyError.localizedDescription ?: @"unknown"];
        if (outError) {
            *outError = copyError;
        }
        return NO;
    }

    [self emitLevel:@"INFO" format:@"[Tendies][Backup] Сохранён снапшот: %@", backupPath];
    return YES;
}


#pragma mark - Grant Cascade (W:1)

- (BOOL)acquireWritableGrantForPath:(NSString *)path
                   forceBypassCache:(BOOL)forceBypassCache {
    [self emitLevel:@"INFO" format:@"[Tendies][Grant] W:1 для %@ (bypass=%d)", path, forceBypassCache];

    if ([self tryGrantCascadeForPath:path forceBypassCache:forceBypassCache]) {
        return YES;
    }

    NSString *containerRoot = self.posterBoardContainerPath;
    if (containerRoot.length > 0 && ![containerRoot isEqualToString:path]) {
        [self emitLevel:@"WARN" format:@"[Tendies][Grant] Повтор W:1 на корень контейнера: %@", containerRoot];
        return [self tryGrantCascadeForPath:containerRoot forceBypassCache:forceBypassCache];
    }

    return NO;
}

- (BOOL)tryGrantCascadeForPath:(NSString *)path
              forceBypassCache:(BOOL)forceBypassCache {
    if ([self tryBookmarkGrantForPath:path requireWritable:YES forceBypassCache:forceBypassCache]) {
        [self emitLevel:@"INFO" format:@"[Tendies][Grant] OK: hd_grant"];
        return YES;
    }
    if ([self tryPhotosGrantForPath:path requireWritable:YES forceBypassCache:forceBypassCache]) {
        [self emitLevel:@"WARN" format:@"[Tendies][Grant] OK: hd_photos_grant"];
        return YES;
    }
    if ([self tryFileIDGrantForPath:path requireWritable:YES forceBypassCache:forceBypassCache]) {
        [self emitLevel:@"WARN" format:@"[Tendies][Grant] OK: hd_fid_grant"];
        return YES;
    }
    return NO;
}

- (BOOL)runGrantRoute:(Hotd0gGrantRoute)route path:(NSString *)path name:(NSString *)name {
    if (path.length == 0) return NO;

    Class shimClass = NSClassFromString(@"Hotd0gExploitShim") ?: [Hotd0gExploitShim class];
    SEL sel = @selector(grantAccessForPath:route:);
    if (![shimClass respondsToSelector:sel]) {
        [self emitLevel:@"ERROR" format:@"[Tendies][Grant] %@ недоступен (нет селектора на Hotd0gExploitShim)", name];
        return NO;
    }
    
    NSDictionary *res = [(id)shimClass grantAccessForPath:path route:route];


    BOOL ok = [res[@"ok"] respondsToSelector:@selector(boolValue)] ? [res[@"ok"] boolValue] : NO;
    if (!ok) {
        [self emitLevel:@"WARN" format:@"[Tendies][Grant] %@ отказ для %@: %@",
         name, path, res[@"error"] ?: @"unknown"];
        return NO;
    }

    [self emitLevel:@"INFO" format:@"[Tendies][Grant] %@ OK для %@", name, path];
    return YES;
}

- (BOOL)tryBookmarkGrantForPath:(NSString *)path requireWritable:(BOOL)writable forceBypassCache:(BOOL)bypass {
    (void)writable; (void)bypass;
    return [self runGrantRoute:Hotd0gGrantRouteBookmark path:path name:@"hd_grant"];
}

- (BOOL)tryPhotosGrantForPath:(NSString *)path requireWritable:(BOOL)writable forceBypassCache:(BOOL)bypass {
    (void)writable; (void)bypass;
    return [self runGrantRoute:Hotd0gGrantRoutePhotosProvider path:path name:@"hd_photos_grant"];
}

- (BOOL)tryFileIDGrantForPath:(NSString *)path requireWritable:(BOOL)writable forceBypassCache:(BOOL)bypass {
    (void)writable; (void)bypass;
    return [self runGrantRoute:Hotd0gGrantRouteFileID path:path name:@"hd_fid_grant"];
}


#pragma mark - Atomic Write

- (BOOL)atomicCopyFromURL:(NSURL *)sourceURL
                   toPath:(NSString *)destinationPath
                    error:(NSError * _Nullable * _Nullable)error {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *parentDir = destinationPath.stringByDeletingLastPathComponent;
    NSString *tempPath = [parentDir stringByAppendingPathComponent:
                          [NSString stringWithFormat:@".%@.tmp", [[NSUUID UUID] UUIDString]]];

    NSData *payload = [NSData dataWithContentsOfURL:sourceURL options:NSDataReadingMappedIfSafe error:error];
    if (!payload || ![payload writeToFile:tempPath options:NSDataWritingAtomic error:error]) {
        return NO;
    }

    NSURL *destURL = [NSURL fileURLWithPath:destinationPath];
    NSURL *tempURL = [NSURL fileURLWithPath:tempPath];

    BOOL ok = [fm fileExistsAtPath:destinationPath]
        ? [fm replaceItemAtURL:destURL withItemAtURL:tempURL backupItemName:nil
                       options:NSFileManagerItemReplacementUsingNewMetadataOnly resultingItemURL:nil error:error]
        : [fm moveItemAtURL:tempURL toURL:destURL error:error];

    if (!ok) {
        [fm removeItemAtPath:tempPath error:nil];
    }
    return ok;
}

#pragma mark - Respring

- (void)respringWithCompletion:(nullable HDTendiesApplyCompletion)completion {
    dispatch_queue_t queue = self.workQueue ?: dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0);
    dispatch_async(queue, ^{
        NSError *error = nil;
        BOOL ok = [self performRespringWithError:&error];
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(ok, error.localizedDescription);
            });
        }
    });
}

- (BOOL)triggerRespringViaFrontBoard {
    Class fbsClass = NSClassFromString(@"FBSSystemService");
    SEL sharedSel = NSSelectorFromString(@"sharedService");
    if (!fbsClass || ![fbsClass respondsToSelector:sharedSel]) {
        return NO;
    }
    id service = ((id (*)(id, SEL))objc_msgSend)(fbsClass, sharedSel);
    if (!service) {
        return NO;
    }
    SEL rebootSel = NSSelectorFromString(@"reboot");
    if ([service respondsToSelector:rebootSel]) {
        ((void (*)(id, SEL))objc_msgSend)(service, rebootSel);
        [self emitLevel:@"INFO" format:@"[Tendies][Respring] FBSSystemService reboot отправлен"];
        return YES;
    }
    return NO;
}

- (BOOL)triggerRespringViaSpringBoardServices {
    void *handle = dlopen("/System/Library/PrivateFrameworks/SpringBoardServices.framework/SpringBoardServices", RTLD_LAZY);
    if (!handle) {
        return NO;
    }

    typedef void (*SBSRestartRenderServerFn)(void);
    SBSRestartRenderServerFn restartFn = (SBSRestartRenderServerFn)dlsym(handle, "SBSRestartRenderServer");
    if (restartFn) {
        restartFn();
        [self emitLevel:@"INFO" format:@"[Tendies][Respring] SBSRestartRenderServer вызван"];
        return YES;
    }
    return NO;
}

- (BOOL)performRespringWithError:(NSError * _Nullable * _Nullable)outError {
    if ([self triggerRespringViaFrontBoard]) {
        return YES;
    }
    if ([self triggerRespringViaSpringBoardServices]) {
        return YES;
    }
    [self emitLevel:@"WARN" format:@"[Tendies][Respring] XPC/SpringBoardServices недоступны из текущей песочницы"];
    if (outError) {
        *outError = [NSError errorWithDomain:@"HDTendiesErrorDomain"
                                       code:403
                                   userInfo:@{NSLocalizedDescriptionKey: @"Респринг заблокирован песочницей; выполните перезапуск вручную"}];
    }
    return NO;
}

#pragma mark - Logging & Helpers

- (void)emitLevel:(NSString *)level format:(NSString *)format, ... {
    va_list args;
    va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);

    NSLog(@"[%@] %@", level, message);
    HDTendiesLogHandler handler = self.logHandler;
    if (handler) {
        handler(level, message);
    }
}

- (NSError *)errorWithCode:(HDTendiesErrorCode)code description:(NSString *)description {
    return [NSError errorWithDomain:kHDTendiesErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey: description}];
}

- (void)finishOnMain:(HDTendiesApplyCompletion)completion success:(BOOL)success message:(nullable NSString *)message {
    if (!completion) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        completion(success, message);
    });
}

@end
