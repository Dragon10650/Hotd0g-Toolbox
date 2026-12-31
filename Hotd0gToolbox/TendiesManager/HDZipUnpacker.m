#import "HDZipUnpacker.h"
#import <zlib.h>
#import <sys/stat.h>
#import <limits.h>
#import <stdlib.h>

NSErrorDomain const HDZipErrorDomain = @"HDZipErrorDomain";

static uint16_t hd_rd16(const uint8_t *p) {
    return (uint16_t)p[0] | ((uint16_t)p[1] << 8);
}

static uint32_t hd_rd32(const uint8_t *p) {
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static NSError *hd_zip_err(HDZipErrorCode code, NSString *msg) {
    return [NSError errorWithDomain:HDZipErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey: msg}];
}

static BOOL hd_is_safe_child_path(NSString *rootReal, NSString *candidatePath, NSString **outResolved) {
    NSString *norm = [candidatePath stringByStandardizingPath];
    // Разбираем компоненты без .. и .
    NSArray<NSString *> *parts = [norm pathComponents];
    NSMutableArray<NSString *> *stack = [NSMutableArray array];
    for (NSString *part in parts) {
        if ([part isEqualToString:@"/"] || part.length == 0 || [part isEqualToString:@"."]) continue;
        if ([part isEqualToString:@".."]) {
            if (stack.count == 0) return NO;
            [stack removeLastObject];
        } else {
            [stack addObject:part];
        }
    }
    NSString *resolved = [@"/" stringByAppendingPathComponent:[stack componentsJoinedByString:@"/"]];
    NSString *prefix = [rootReal hasSuffix:@"/"] ? rootReal : [rootReal stringByAppendingString:@"/"];
    if (![resolved hasPrefix:prefix] && ![resolved isEqualToString:rootReal]) {
        return NO;
    }
    if (outResolved) *outResolved = resolved;
    return YES;
}

@implementation HDZipUnpacker

+ (BOOL)unzipFileAtPath:(NSString *)zipPath
            toDirectory:(NSString *)destinationDir
         maxTotalBytes:(uint64_t)maxTotalBytes
                  error:(NSError * _Nullable * _Nullable)error {
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm createDirectoryAtPath:destinationDir withIntermediateDirectories:YES attributes:nil error:error]) {
        return NO;
    }

    char realRootBuf[PATH_MAX];
    if (!realpath(destinationDir.fileSystemRepresentation, realRootBuf)) {
        if (error) *error = hd_zip_err(HDZipErrorIOFailed, @"Не удалось разрешить целевую директорию");
        return NO;
    }
    NSString *rootReal = [NSString stringWithUTF8String:realRootBuf];

    FILE *fp = fopen(zipPath.fileSystemRepresentation, "rb");
    if (!fp) {
        if (error) *error = hd_zip_err(HDZipErrorOpenFailed, @"Не удалось открыть ZIP/tendies архив");
        return NO;
    }

    BOOL success = NO;
    uint8_t *cdBuf = NULL;

    if (fseeko(fp, 0, SEEK_END) != 0) goto cleanup;
    off_t fileSize = ftello(fp);
    if (fileSize < 22) {
        if (error) *error = hd_zip_err(HDZipErrorInvalidArchive, @"Файл слишком мал для ZIP");
        goto cleanup;
    }

    // Поиск End of Central Directory (EOCD) в последних 65557 байтах
    off_t searchStart = fileSize > 65557 ? fileSize - 65557 : 0;
    size_t searchLen = (size_t)(fileSize - searchStart);
    uint8_t *tail = malloc(searchLen);
    if (!tail) goto cleanup;

    fseeko(fp, searchStart, SEEK_SET);
    if (fread(tail, 1, searchLen, fp) != searchLen) {
        free(tail);
        goto cleanup;
    }

    off_t eocdOffset = -1;
    for (ssize_t i = (ssize_t)searchLen - 22; i >= 0; i--) {
        if (hd_rd32(tail + i) == 0x06054b50U) {
            uint16_t commentLen = hd_rd16(tail + i + 20);
            if ((size_t)i + 22 + commentLen <= searchLen) {
                eocdOffset = searchStart + i;
                break;
            }
        }
    }
    free(tail);

    if (eocdOffset < 0) {
        if (error) *error = hd_zip_err(HDZipErrorInvalidArchive, @"EOCD не найден (возможно, не ZIP или ZIP64)");
        goto cleanup;
    }

    uint8_t eocd[22];
    fseeko(fp, eocdOffset, SEEK_SET);
    if (fread(eocd, 1, 22, fp) != 22) goto cleanup;

    uint16_t entryCount = hd_rd16(eocd + 10);
    uint32_t cdSize = hd_rd32(eocd + 12);
    uint32_t cdOffset = hd_rd32(eocd + 16);

    if ((off_t)cdOffset + (off_t)cdSize > fileSize) {
        if (error) *error = hd_zip_err(HDZipErrorInvalidArchive, @"Повреждённый Central Directory");
        goto cleanup;
    }

    cdBuf = malloc(cdSize ? cdSize : 1);
    if (!cdBuf) goto cleanup;
    fseeko(fp, cdOffset, SEEK_SET);
    if (fread(cdBuf, 1, cdSize, fp) != cdSize) goto cleanup;

    uint64_t totalExtracted = 0;
    size_t pos = 0;

    for (uint16_t i = 0; i < entryCount; i++) {
        if (pos + 46 > cdSize) {
            if (error) *error = hd_zip_err(HDZipErrorInvalidArchive, @"Обрезанная запись Central Directory");
            goto cleanup;
        }
        const uint8_t *hdr = cdBuf + pos;
        if (hd_rd32(hdr) != 0x02014b50U) {
            if (error) *error = hd_zip_err(HDZipErrorInvalidArchive, @"Неверная сигнатура Central Directory");
            goto cleanup;
        }

        uint16_t method = hd_rd16(hdr + 10);
        uint32_t compSize = hd_rd32(hdr + 20);
        uint32_t uncompSize = hd_rd32(hdr + 24);
        uint16_t nameLen = hd_rd16(hdr + 28);
        uint16_t extraLen = hd_rd16(hdr + 30);
        uint16_t commentLen = hd_rd16(hdr + 32);
        uint32_t externalAttr = hd_rd32(hdr + 38);
        uint32_t localOffset = hd_rd32(hdr + 42);

        if (pos + 46 + nameLen + extraLen + commentLen > cdSize) {
            if (error) *error = hd_zip_err(HDZipErrorInvalidArchive, @"Некорректная длина имени в ZIP");
            goto cleanup;
        }

        NSString *entryName = [[NSString alloc] initWithBytes:(hdr + 46) length:nameLen encoding:NSUTF8StringEncoding];
        if (!entryName) entryName = [[NSString alloc] initWithBytes:(hdr + 46) length:nameLen encoding:NSISOLatin1StringEncoding];
        pos += 46 + nameLen + extraLen + commentLen;

        if (!entryName || entryName.length == 0 || [entryName hasPrefix:@"/"]) {
            if (error) *error = hd_zip_err(HDZipErrorZipSlip, @"Недопустимый путь в архиве");
            goto cleanup;
        }

        // Блокируем symlinks
        mode_t unixMode = (mode_t)(externalAttr >> 16);
        if ((unixMode & S_IFMT) == S_IFLNK) {
            if (error) *error = hd_zip_err(HDZipErrorSymlinkBlocked, @"Symlink в архиве заблокирован");
            goto cleanup;
        }

        BOOL isDir = [entryName hasSuffix:@"/"];
        NSString *rawTarget = [rootReal stringByAppendingPathComponent:entryName];
        NSString *safeTarget = nil;
        if (!hd_is_safe_child_path(rootReal, rawTarget, &safeTarget)) {
            if (error) *error = hd_zip_err(HDZipErrorZipSlip, [NSString stringWithFormat:@"Zip-slip заблокирован: %@", entryName]);
            goto cleanup;
        }

        if (isDir) {
            if (![fm createDirectoryAtPath:safeTarget withIntermediateDirectories:YES attributes:nil error:error]) goto cleanup;
            continue;
        }

        NSString *parentDir = [safeTarget stringByDeletingLastPathComponent];
        if (![fm createDirectoryAtPath:parentDir withIntermediateDirectories:YES attributes:nil error:error]) goto cleanup;

        if (maxTotalBytes > 0 && (totalExtracted + uncompSize > maxTotalBytes)) {
            if (error) *error = hd_zip_err(HDZipErrorSizeLimitExceeded, @"Превышен лимит размера распаковки");
            goto cleanup;
        }

        // Читаем Local File Header
        uint8_t lfh[30];
        fseeko(fp, localOffset, SEEK_SET);
        if (fread(lfh, 1, 30, fp) != 30 || hd_rd32(lfh) != 0x04034b50U) {
            if (error) *error = hd_zip_err(HDZipErrorInvalidArchive, @"Повреждённый Local File Header");
            goto cleanup;
        }
        uint16_t lfhNameLen = hd_rd16(lfh + 26);
        uint16_t lfhExtraLen = hd_rd16(lfh + 28);
        off_t dataOffset = (off_t)localOffset + 30 + lfhNameLen + lfhExtraLen;
        if (dataOffset + (off_t)compSize > fileSize) goto cleanup;

        FILE *out = fopen(safeTarget.fileSystemRepresentation, "wb");
        if (!out) {
            if (error) *error = hd_zip_err(HDZipErrorIOFailed, @"Не удалось создать файл при распаковке");
            goto cleanup;
        }

        fseeko(fp, dataOffset, SEEK_SET);
        uint8_t inBuf[16384];
        uint8_t outBuf[16384];
        uint64_t writtenForEntry = 0;
        BOOL entryOK = YES;

        if (method == 0) {
            // STORE
            uint32_t rem = compSize;
            while (rem > 0) {
                size_t chunk = rem > sizeof(inBuf) ? sizeof(inBuf) : rem;
                if (fread(inBuf, 1, chunk, fp) != chunk) { entryOK = NO; break; }
                if (fwrite(inBuf, 1, chunk, out) != chunk) { entryOK = NO; break; }
                rem -= (uint32_t)chunk;
                writtenForEntry += chunk;
                totalExtracted += chunk;
                if (maxTotalBytes > 0 && totalExtracted > maxTotalBytes) { entryOK = NO; break; }
            }
        } else if (method == 8) {
            // DEFLATE
            z_stream strm;
            memset(&strm, 0, sizeof(strm));
            if (inflateInit2(&strm, -MAX_WBITS) != Z_OK) {
                entryOK = NO;
            } else {
                uint32_t rem = compSize;
                int ret = Z_OK;
                while (rem > 0 || strm.avail_in > 0) {
                    if (strm.avail_in == 0 && rem > 0) {
                        size_t chunk = rem > sizeof(inBuf) ? sizeof(inBuf) : rem;
                        if (fread(inBuf, 1, chunk, fp) != chunk) { ret = Z_ERRNO; break; }
                        strm.next_in = inBuf;
                        strm.avail_in = (uInt)chunk;
                        rem -= (uint32_t)chunk;
                    }
                    do {
                        strm.next_out = outBuf;
                        strm.avail_out = sizeof(outBuf);
                        ret = inflate(&strm, Z_NO_FLUSH);
                        if (ret == Z_STREAM_ERROR || ret == Z_DATA_ERROR || ret == Z_MEM_ERROR) break;
                        size_t have = sizeof(outBuf) - strm.avail_out;
                        if (have > 0) {
                            if (fwrite(outBuf, 1, have, out) != have) { ret = Z_ERRNO; break; }
                            writtenForEntry += have;
                            totalExtracted += have;
                            if (maxTotalBytes > 0 && totalExtracted > maxTotalBytes) { ret = Z_DATA_ERROR; break; }
                        }
                    } while (strm.avail_out == 0);
                    if (ret == Z_STREAM_END || ret < 0) break;
                }
                inflateEnd(&strm);
                if (ret != Z_STREAM_END && ret != Z_OK) entryOK = NO;
            }
        } else {
            if (error) *error = hd_zip_err(HDZipErrorUnsupportedCompression, @"Неподдерживаемый метод сжатия ZIP");
            entryOK = NO;
        }

        fclose(out);
        (void)writtenForEntry;
        if (!entryOK) {
            unlink(safeTarget.fileSystemRepresentation);
            if (error && !*error) *error = hd_zip_err(HDZipErrorInflateFailed, @"Ошибка распаковки записи");
            goto cleanup;
        }
    }

    success = YES;

cleanup:
    free(cdBuf);
    fclose(fp);
    return success;
}

@end
