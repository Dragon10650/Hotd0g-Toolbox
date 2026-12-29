#import "HDTendiesWallpaperManager.h"
#import <UIKit/UIKit.h>

#import "Hotd0gExploitShim.h"

static NSString * const kHDTendiesErrorDomain = @"com.hotd0gtoolbox.tendies";
static NSString * const kHDTendiesDefaultTargetDir = @"/private/var/mobile/Library/SpringBoard";

typedef NS_ENUM(NSInteger, HDTendiesErrorCode) {
    HDTendiesErrorInvalidFile = 1001,
    HDTendiesErrorEmptyFile   = 1002,
    HDTendiesErrorBackupFail  = 1003,
    HDTendiesErrorGrantFail   = 1004,
    HDTendiesErrorWriteFail   = 1005,
};

@implementation HDTendiesBackupEntry
@end

@interface HDTendiesWallpaperManager ()
@property (nonatomic, strong) dispatch_queue_t workQueue;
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
        _targetDirectory = kHDTendiesDefaultTargetDir;
    }
    return self;
}

#pragma mark - Validation

- (BOOL)validateTendiesPackageAtURL:(NSURL *)fileURL
                              error:(NSError * _Nullable * _Nullable)error {
    if (!fileURL || !fileURL.isFileURL) {
        if (error) {
            *error = [self errorWithCode:HDTendiesErrorInvalidFile
                             description:@"Некорректный путь к файлу .tendies."];
        }
        return NO;
    }

    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL isDir = NO;
    if (![fm fileExistsAtPath:fileURL.path isDirectory:&isDir] || isDir) {
        if (error) {
            *error = [self errorWithCode:HDTendiesErrorInvalidFile
                             description:@"Файл .tendies не найден или является директорией."];
        }
        return NO;
    }

    if (![fileURL.pathExtension.lowercaseString isEqualToString:@"tendies"]) {
        if (error) {
            *error = [self errorWithCode:HDTendiesErrorInvalidFile
                             description:@"Ожидается файл с расширением .tendies."];
        }
        return NO;
    }

    NSDictionary *attrs = [fm attributesOfItemAtPath:fileURL.path error:error];
    unsigned long long fileSize = [attrs[NSFileSize] unsignedLongLongValue];
    if (fileSize == 0) {
        if (error) {
            *error = [self errorWithCode:HDTendiesErrorEmptyFile
                             description:@"Файл .tendies пуст (0 байт)."];
        }
        return NO;
    }

    NSFileHandle *handle = [NSFileHandle fileHandleForReadingAtPath:fileURL.path];
    NSData *header = [handle readDataOfLength:4];
    [handle closeFile];

    if (header.length < 4) {
        if (error) {
            *error = [self errorWithCode:HDTendiesErrorInvalidFile
                             description:@"Не удалось прочитать заголовок пакета."];
        }
        return NO;
    }

    const uint8_t *bytes = header.bytes;
    BOOL isZipMagic = (bytes[0] == 0x50 && bytes[1] == 0x4B &&
                       ((bytes[2] == 0x03 && bytes[3] == 0x04) ||
                        (bytes[2] == 0x05 && bytes[3] == 0x06)));
    if (!isZipMagic) {
        if (error) {
            *error = [self errorWithCode:HDTendiesErrorInvalidFile
                             description:@"Заголовок файла не соответствует формату .tendies (ZIP)."];
        }
        return NO;
    }

    return YES;
}

#pragma mark - Apply

- (void)applyTendiesPackageAtURL:(NSURL *)fileURL
                    createBackup:(BOOL)createBackup
                forceBypassCache:(BOOL)forceBypassCache
                      completion:(HDTendiesApplyCompletion)completion {
    dispatch_async(self.workQueue, ^{
        NSError *validationError = nil;
        if (![self validateTendiesPackageAtURL:fileURL error:&validationError]) {
            [self emitLevel:@"ERROR" format:@"[Tendies] Валидация не пройдена: %@", validationError.localizedDescription];
            [self finishOnMain:completion success:NO message:validationError.localizedDescription];
            return;
        }

        NSString *targetDir = self.targetDirectory.length > 0 ? self.targetDirectory : kHDTendiesDefaultTargetDir;
        NSString *targetFilePath = [targetDir stringByAppendingPathComponent:fileURL.lastPathComponent];

        [self emitLevel:@"INFO" format:@"[Tendies] Применение %@ -> %@", fileURL.lastPathComponent, targetDir];

        if (![self acquireWritableGrantForPath:targetDir forceBypassCache:forceBypassCache]) {
            NSString *msg = [NSString stringWithFormat:@"Нет W:1 доступа к %@", targetDir];
            [self emitLevel:@"ERROR" format:@"[Tendies] %@", msg];
            [self finishOnMain:completion success:NO message:msg];
            return;
        }

        NSFileManager *fm = [NSFileManager defaultManager];
        if (createBackup && [fm fileExistsAtPath:targetFilePath]) {
            NSError *backupError = nil;
            NSString *backupPath = [self saveBackupToDocumentsForOriginalPath:targetFilePath error:&backupError];
            if (!backupPath) {
                NSString *msg = [NSString stringWithFormat:@"Бэкап не удался: %@", backupError.localizedDescription];
                [self emitLevel:@"ERROR" format:@"[Tendies] %@", msg];
                [self finishOnMain:completion success:NO message:msg];
                return;
            }
            [self emitLevel:@"INFO" format:@"[Tendies] Бэкап создан: %@", backupPath];
        }

        NSError *writeError = nil;
        if (![self atomicCopyFromURL:fileURL toPath:targetFilePath error:&writeError]) {
            NSString *msg = [NSString stringWithFormat:@"Ошибка записи: %@", writeError.localizedDescription];
            [self emitLevel:@"ERROR" format:@"[Tendies] %@", msg];
            [self finishOnMain:completion success:NO message:msg];
            return;
        }

        [self emitLevel:@"INFO" format:@"[Tendies] Записано: %@", targetFilePath];
        [self finishOnMain:completion success:YES message:nil];
    });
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
        if (!originalPath.length || !backupPath.length) continue;
        if (![fm fileExistsAtPath:backupPath]) continue;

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
    dispatch_async(self.workQueue, ^{
        if (!entry.originalPath.length || !entry.backupPath.length) {
            [self finishOnMain:completion success:NO message:@"Некорректная запись бэкапа."];
            return;
        }

        NSString *targetDir = entry.originalPath.stringByDeletingLastPathComponent;
        [self emitLevel:@"INFO" format:@"[Tendies] Откат %@ -> %@", entry.backupPath.lastPathComponent, entry.originalPath];

        if (![self acquireWritableGrantForPath:targetDir forceBypassCache:forceBypassCache]) {
            NSString *msg = [NSString stringWithFormat:@"Нет W:1 доступа для отката в %@", targetDir];
            [self emitLevel:@"ERROR" format:@"[Tendies] %@", msg];
            [self finishOnMain:completion success:NO message:msg];
            return;
        }

        NSError *writeError = nil;
        NSURL *backupURL = [NSURL fileURLWithPath:entry.backupPath];
        if (![self atomicCopyFromURL:backupURL toPath:entry.originalPath error:&writeError]) {
            NSString *msg = [NSString stringWithFormat:@"Ошибка отката: %@", writeError.localizedDescription];
            [self emitLevel:@"ERROR" format:@"[Tendies] %@", msg];
            [self finishOnMain:completion success:NO message:msg];
            return;
        }

        [self emitLevel:@"INFO" format:@"[Tendies] Восстановлено: %@", entry.originalPath];
        [self finishOnMain:completion success:YES message:nil];
    });
}

- (nullable NSString *)saveBackupToDocumentsForOriginalPath:(NSString *)originalPath
                                                      error:(NSError * _Nullable * _Nullable)error {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *backupsDir = [self backupsDirectoryPath];
    if (![fm createDirectoryAtPath:backupsDir withIntermediateDirectories:YES attributes:nil error:error]) {
        return nil;
    }

    NSString *timestamp = [NSString stringWithFormat:@"%.0f", [NSDate date].timeIntervalSince1970];
    NSString *backupName = [NSString stringWithFormat:@"%@_%@", timestamp, originalPath.lastPathComponent];
    NSString *backupPath = [backupsDir stringByAppendingPathComponent:backupName];

    if (![fm copyItemAtPath:originalPath toPath:backupPath error:error]) {
        return nil;
    }

    NSDictionary *meta = @{
        @"originalPath": originalPath,
        @"backupPath": backupPath,
        @"createdAt": timestamp
    };
    NSString *metaPath = [backupPath stringByAppendingPathExtension:@"meta.plist"];
    [meta writeToFile:metaPath atomically:YES];
    return backupPath;
}

#pragma mark - Grant Cascade (W:1)

- (BOOL)acquireWritableGrantForPath:(NSString *)path
                   forceBypassCache:(BOOL)forceBypassCache {
    [self emitLevel:@"INFO" format:@"[Tendies][Grant] W:1 для %@ (bypassCache=%d)", path, forceBypassCache];

    if ([self tryBookmarkGrantForPath:path requireWritable:YES forceBypassCache:forceBypassCache]) {
        [self emitLevel:@"INFO" format:@"[Tendies][Grant] OK: hd_grant (bookmark)"];
        return YES;
    }
    if ([self tryPhotosGrantForPath:path requireWritable:YES forceBypassCache:forceBypassCache]) {
        [self emitLevel:@"WARN" format:@"[Tendies][Grant] OK: hd_photos_grant (photosProvider)"];
        return YES;
    }
    if ([self tryFileIDGrantForPath:path requireWritable:YES forceBypassCache:forceBypassCache]) {
        [self emitLevel:@"WARN" format:@"[Tendies][Grant] OK: hd_fid_grant (fileID)"];
        return YES;
    }
    return NO;
}

- (BOOL)tryBookmarkGrantForPath:(NSString *)path requireWritable:(BOOL)writable forceBypassCache:(BOOL)bypass {
    // TODO: Подключить hd_grant
    return NO;
}

- (BOOL)tryPhotosGrantForPath:(NSString *)path requireWritable:(BOOL)writable forceBypassCache:(BOOL)bypass {
    // TODO: Подключить hd_photos_grant
    return NO;
}

- (BOOL)tryFileIDGrantForPath:(NSString *)path requireWritable:(BOOL)writable forceBypassCache:(BOOL)bypass {
    // TODO: Подключить hd_fid_grant
    return NO;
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

    BOOL ok = NO;
    if ([fm fileExistsAtPath:destinationPath]) {
        ok = [fm replaceItemAtURL:destURL
                    withItemAtURL:tempURL
                   backupItemName:nil
                          options:NSFileManagerItemReplacementUsingNewMetadataOnly
                 resultingItemURL:nil
                            error:error];
    } else {
        ok = [fm moveItemAtURL:tempURL toURL:destURL error:error];
    }

    if (!ok) {
        [fm removeItemAtPath:tempPath error:nil];
    }
    return ok;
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
    return [NSError errorWithDomain:kHDTendiesErrorDomain
                               code:code
                           userInfo:@{NSLocalizedDescriptionKey: description}];
}

- (void)finishOnMain:(HDTendiesApplyCompletion)completion
             success:(BOOL)success
             message:(nullable NSString *)message {
    if (!completion) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        completion(success, message);
    });
}

@end
