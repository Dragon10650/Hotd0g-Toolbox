#import "HDTendiesWallpaperManager.h"
#import "HDZipUnpacker.h"
#import "Hotd0gExploitShim.h"
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>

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
                forceBypassCache:(BOOL)forceBypassCache
                      completion:(HDTendiesApplyCompletion)completion {

    dispatch_queue_t queue = self.workQueue ?: dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0);
    dispatch_async(queue, ^{
        NSError *error = nil;
        BOOL ok = [self applyTendiesPackageAtURL:fileURL
                               forceBypassCache:forceBypassCache
                                  respringAfter:NO
                                          error:&error];

        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(ok, error);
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

- (BOOL)verifyTargetWritableAtPath:(NSString *)targetPath error:(NSError * _Nullable * _Nullable)outError {
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:targetPath]) {
        if (outError) {
            *outError = [self errorWithCode:HDTendiesErrorInvalidFile
                                description:@"Целевой каталог PosterBoard не найден (возможно, W:0)."];
        }
        return NO;
    }
    if (![fm isWritableFileAtPath:targetPath]) {
        if (outError) {
            *outError = [self errorWithCode:HDTendiesErrorInvalidFile
                                description:@"Нет прав на запись в PosterBoard (W:0); запись отменена."];
        }
        return NO;
    }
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

        // Проверка W:0: грант мог вернуться, но фактической записи в targetPath нет
        NSError *writeErr = nil;
        if (![fm fileExistsAtPath:targetPath] || ![fm isWritableFileAtPath:targetPath]) {
            writeErr = [NSError errorWithDomain:@"HDTendiesErrorDomain"
                                           code:13
                                       userInfo:@{NSLocalizedDescriptionKey: @"Нет прав на запись (W:0) в целевой каталог PosterBoard"}];
            [self emitLevel:@"WARN" format:@"[Tendies][Apply] %@", writeErr.localizedDescription];
            if (outError) {
                *outError = writeErr;
            }
            return NO;
        }

        applied = [self copyTendiesPayloadFromDirectory:preparedDir
                                          toTargetPath:targetPath
                                                 error:&writeErr];
        if (!applied || writeErr != nil) {
            NSError *effectiveError = writeErr ?: [NSError errorWithDomain:@"HDTendiesErrorDomain"
                                                                     code:14
                                                                 userInfo:@{NSLocalizedDescriptionKey: @"Копирование в PosterBoard не выполнено (возможен W:0)"}];
            [self emitLevel:@"WARN" format:@"[Tendies][Apply] Ошибка записи: %@", effectiveError.localizedDescription];
            if (outError) {
                *outError = effectiveError;
            }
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

static NSString * const kHDNeoSpringHTML =
    @"<!DOCTYPE html><html><body>"
     "<iframe id=\"frame\" srcdoc=\"\" sandbox=\"allow-forms allow-modals allow-orientation-lock "
     "allow-pointer-lock allow-popups allow-presentation allow-scripts\"></iframe>"
     "<script>"
     "const frame = document.getElementById('frame');"
     "const funfun = `"
     "<html><body><script>"
     "const container = document.createElement('div');"
     "container.style.cssText = 'perspective: 1px; perspective-origin: 9999999% 9999999%;';"
     "document.body.appendChild(container);"
     "for (let i = 0; i < 500; i++) {"
     "  let d = document.createElement('div');"
     "  d.style.cssText = 'position: absolute; width: 100vw; height: 100vh; backdrop-filter: blur(100px); "
     " -webkit-backdrop-filter: blur(100px); transform: translate3d(100000px, 100000px, ' + i + 'px) rotateY(90deg);';"
     "  container.appendChild(d);"
     "}"
     "setInterval(() => {"
     "  navigator.share({ title: 'R', text: 'R'.repeat(100000) }).catch(() => {});"
     "  let x = new Uint8Array(1024 * 1024 * 10);"
     "  crypto.getRandomValues(x);"
     "}, 0);"
     "<\\/script></body></html>`;"
     "frame.srcdoc = funfun;"
     "</script></body></html>";

- (void)triggerNeoSpringViaWebKitCompletion:(void (^)(BOOL triggered))completion {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *hostWindow = nil;
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]]) {
                UIWindowScene *ws = (UIWindowScene *)scene;
                for (UIWindow *w in ws.windows) {
                    if (w.isKeyWindow) { hostWindow = w; break; }
                }
                if (!hostWindow) hostWindow = ws.windows.firstObject;
                if (hostWindow) break;
            }
        }

        if (!hostWindow) {
            if (completion) completion(NO);
            return;
        }

        WKWebViewConfiguration *cfg = [[WKWebViewConfiguration alloc] init];
        WKWebView *webView = [[WKWebView alloc] initWithFrame:hostWindow.bounds configuration:cfg];
        webView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        webView.backgroundColor = [UIColor blackColor];
        webView.opaque = YES;
        webView.navigationDelegate = (id<WKNavigationDelegate>)self;
        [hostWindow addSubview:webView];

        // Удерживаем webView до завершения триггера или тайм-аута, чтобы ARC не снял его раньше времени
        objc_setAssociatedObject(self, @selector(triggerNeoSpringViaWebKitCompletion:), webView, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

        __block BOOL finished = NO;
        void (^finish)(BOOL) = ^(BOOL ok) {
            if (finished) return;
            finished = YES;
            objc_setAssociatedObject(self, @selector(triggerNeoSpringViaWebKitCompletion:), nil, OBJC_ASSOCIATION_ASSIGN);
            [webView stopLoading];
            [webView removeFromSuperview];
            if (completion) completion(ok);
        };

        // Небольшая задержка перед стартом, как в neospring.swift (250 мс)
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (finished) return;
            [webView loadHTMLString:kHDNeoSpringHTML baseURL:nil];
        });

        // Если респринг не сработал за 4 сек — честно возвращаем NO, чтобы UI не висел
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            finish(NO);
        });
    });
}

- (BOOL)performRespringWithError:(NSError * _Nullable * _Nullable)outError {
    if ([self triggerRespringViaFrontBoard]) {
        return YES;
    }
    if ([self triggerRespringViaSpringBoardServices]) {
        return YES;
    }

    dispatch_semaphore_t sema = dispatch_semaphore_create(0);
    __block BOOL neoTriggered = NO;
    [self triggerNeoSpringViaWebKitCompletion:^(BOOL triggered) {
        neoTriggered = triggered;
        dispatch_semaphore_signal(sema);
    }];
    dispatch_semaphore_wait(sema, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)));

    if (neoTriggered) {
        [self emitLevel:@"INFO" format:@"[Tendies][Respring] NeoSpring (WebKit) триггер отправлен"];
        return YES;
    }

    [self emitLevel:@"WARN" format:@"[Tendies][Respring] Все методы респринга недоступны"];
    if (outError) {
        *outError = [self errorWithCode:HDTendiesErrorInvalidFile
                            description:@"Респринг не сработал; выполните перезапуск вручную"];
    }
    return NO;
}

#pragma mark - WKNavigationDelegate (диагностика обрыва процесса)

- (void)webViewWebContentProcessDidTerminate:(WKWebView *)webView {
    (void)webView;
    [self emitLevel:@"INFO" format:@"[Tendies][Respring] WebContent процесс завершён"];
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
