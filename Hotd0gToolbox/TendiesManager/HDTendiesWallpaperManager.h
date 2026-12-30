#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^HDTendiesLogHandler)(NSString *level, NSString *message);
typedef void (^HDTendiesApplyCompletion)(BOOL success, NSString * _Nullable errorMessage);

@interface HDTendiesBackupEntry : NSObject
@property (nonatomic, copy) NSString *originalPath;
@property (nonatomic, copy) NSString *backupPath;
@property (nonatomic, copy) NSString *metaPath;
@property (nonatomic, copy) NSString *timestamp;
@end

@interface HDTendiesWallpaperManager : NSObject

@property (nonatomic, copy, nullable) HDTendiesLogHandler logHandler;
@property (nonatomic, copy, nullable) NSString *posterBoardContainerPath;
@property (nonatomic, copy) NSString *wallpaperStorageSubpath;
@property (nonatomic, copy, nullable) NSString *targetDirectory;

+ (instancetype)sharedManager;

- (void)setManualContainerPathOrUUID:(NSString *)pathOrUUID;
- (void)clearManualContainerOverride;
- (nullable NSString *)discoverPosterBoardContainerPath;
- (nullable NSString *)resolvePosterBoardStorageDirectory;

- (BOOL)validateTendiesPackageAtURL:(NSURL *)fileURL
                              error:(NSError * _Nullable * _Nullable)error;

- (void)applyTendiesPackageAtURL:(NSURL *)fileURL
                    createBackup:(BOOL)createBackup
                forceBypassCache:(BOOL)forceBypassCache
                      completion:(HDTendiesApplyCompletion)completion;

- (NSArray<HDTendiesBackupEntry *> *)availableBackups;

- (void)restoreBackupEntry:(HDTendiesBackupEntry *)entry
          forceBypassCache:(BOOL)forceBypassCache
                completion:(HDTendiesApplyCompletion)completion;

- (void)respringWithCompletion:(nullable HDTendiesApplyCompletion)completion;

@end

NS_ASSUME_NONNULL_END
