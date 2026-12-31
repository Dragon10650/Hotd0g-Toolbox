#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSErrorDomain const HDZipErrorDomain;

typedef NS_ERROR_ENUM(NSInteger, HDZipErrorCode) {
    HDZipErrorOpenFailed = 1,
    HDZipErrorInvalidArchive = 2,
    HDZipErrorUnsupportedCompression = 3,
    HDZipErrorZipSlip = 4,
    HDZipErrorSymlinkBlocked = 5,
    HDZipErrorSizeLimitExceeded = 6,
    HDZipErrorInflateFailed = 7,
    HDZipErrorIOFailed = 8,
};

@interface HDZipUnpacker : NSObject

+ (BOOL)unzipFileAtPath:(NSString *)zipPath
            toDirectory:(NSString *)destinationDir
         maxTotalBytes:(uint64_t)maxTotalBytes
                  error:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
