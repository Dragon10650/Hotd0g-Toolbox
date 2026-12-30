#import "HDTendiesWallpaperViewController.h"
#import "HDTendiesWallpaperManager.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

@interface HDTendiesWallpaperViewController () <UIDocumentPickerDelegate>
@property (nonatomic, strong, nullable) NSURL *selectedURL;
@property (nonatomic, strong) UISwitch *backupSwitch;
@property (nonatomic, strong) UISwitch *bypassCacheSwitch;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UIButton *applyButton;
@property (nonatomic, strong) UIButton *restoreButton;
@end

@implementation HDTendiesWallpaperViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Tendies Обои";
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    [self setupUI];
}

- (void)setupUI {
    UIButton *pickButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [pickButton setTitle:@"Выбрать .tendies" forState:UIControlStateNormal];
    [pickButton addTarget:self action:@selector(pickTendiesFile) forControlEvents:UIControlEventTouchUpInside];

    self.backupSwitch = [UISwitch new];
    self.backupSwitch.on = YES;
    UILabel *backupLabel = [UILabel new];
    backupLabel.text = @"Бэкап в Documents";

    self.bypassCacheSwitch = [UISwitch new];
    UILabel *bypassLabel = [UILabel new];
    bypassLabel.text = @"forceBypassCache";

self.applyButton = [UIButton buttonWithType:UIButtonTypeSystem];
[self.applyButton setTitle:@"Применить .tendies" forState:UIControlStateNormal];
if (@available(iOS 15.0, *)) {
    UIButtonConfiguration *config = [UIButtonConfiguration filledButtonConfiguration];
    config.title = @"Применить .tendies";
    self.applyButton.configuration = config;
    } else {
        self.applyButton.backgroundColor = UIColor.systemBlueColor;
        [self.applyButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    }
    self.applyButton.enabled = NO;
    [self.applyButton addTarget:self action:@selector(applySelected) forControlEvents:UIControlEventTouchUpInside];
    
    self.restoreButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.restoreButton setTitle:@"Откатить последний бэкап" forState:UIControlStateNormal];
    [self.restoreButton addTarget:self action:@selector(restoreLatestBackup) forControlEvents:UIControlEventTouchUpInside];

    self.statusLabel = [UILabel new];
    self.statusLabel.numberOfLines = 0;
    self.statusLabel.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightRegular];
    self.statusLabel.text = @"Файл не выбран.";

    UIStackView *backupRow = [[UIStackView alloc] initWithArrangedSubviews:@[backupLabel, self.backupSwitch]];
    backupRow.distribution = UIStackViewDistributionEqualSpacing;

    UIStackView *bypassRow = [[UIStackView alloc] initWithArrangedSubviews:@[bypassLabel, self.bypassCacheSwitch]];
    bypassRow.distribution = UIStackViewDistributionEqualSpacing;

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[
        pickButton, backupRow, bypassRow, self.applyButton, self.restoreButton, self.statusLabel
    ]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 16;
    stack.translatesAutoresizingMaskIntoConstraints = NO;

    [self.view addSubview:stack];
    UILayoutGuide *guide = self.view.safeAreaLayoutGuide;
    NSMutableArray<UTType *> *types = [NSMutableArray array];
    UTType *tendiesType = [UTType typeWithFilenameExtension:@"tendies"];
    if (tendiesType) {
        [types addObject:tendiesType];
    }
    [types addObject:UTTypeData];

UIDocumentPickerViewController *picker =
    [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:types];
}

- (void)pickTendiesFile {
    NSMutableArray<UTType *> *types = [NSMutableArray array];
    UTType *tendiesType = [UTType typeWithFilenameExtension:@"tendies"];
    if (tendiesType) {
        [types addObject:tendiesType];
    }
    [types addObject:UTTypeData];

    UIDocumentPickerViewController *picker =
        [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:types];
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    if (!url) return;

    NSError *error = nil;
    if (![[HDTendiesWallpaperManager sharedManager] validateTendiesPackageAtURL:url error:&error]) {
        self.statusLabel.text = [NSString stringWithFormat:@"Ошибка: %@", error.localizedDescription];
        self.applyButton.enabled = NO;
        return;
    }

    self.selectedURL = url;
    self.applyButton.enabled = YES;
    self.statusLabel.text = [NSString stringWithFormat:@"Выбран: %@", url.lastPathComponent];
}

- (void)applySelected {
    if (!self.selectedURL) return;
    self.applyButton.enabled = NO;

    BOOL needScope = [self.selectedURL startAccessingSecurityScopedResource];
    [[HDTendiesWallpaperManager sharedManager] applyTendiesPackageAtURL:self.selectedURL
                                                        createBackup:self.backupSwitch.on
                                                    forceBypassCache:self.bypassCacheSwitch.on
                                                          completion:^(BOOL success, NSString * _Nullable errorMessage) {
        if (needScope) {
            [self.selectedURL stopAccessingSecurityScopedResource];
        }
        self.applyButton.enabled = YES;
        self.statusLabel.text = success ? @"Применено успешно." : [NSString stringWithFormat:@"Сбой: %@", errorMessage];
    }];
}

- (void)restoreLatestBackup {
    HDTendiesBackupEntry *latest = [[HDTendiesWallpaperManager sharedManager] availableBackups].firstObject;
    if (!latest) {
        self.statusLabel.text = @"Бэкапы в Documents не найдены.";
        return;
    }

    self.restoreButton.enabled = NO;
    [[HDTendiesWallpaperManager sharedManager] restoreBackupEntry:latest
                                                forceBypassCache:self.bypassCacheSwitch.on
                                                      completion:^(BOOL success, NSString * _Nullable errorMessage) {
        self.restoreButton.enabled = YES;
        self.statusLabel.text = success
            ? [NSString stringWithFormat:@"Восстановлено: %@", latest.originalPath.lastPathComponent]
            : [NSString stringWithFormat:@"Ошибка отката: %@", errorMessage];
    }];
}

@end
