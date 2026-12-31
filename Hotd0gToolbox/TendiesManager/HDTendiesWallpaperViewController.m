#import "HDTendiesWallpaperViewController.h"
#import "HDTendiesWallpaperManager.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

@interface HDTendiesWallpaperViewController () <UIDocumentPickerDelegate>
@property (nonatomic, strong, nullable) NSURL *selectedURL;
@property (nonatomic, strong) UILabel *pathLabel;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UISwitch *bypassSwitch;
@property (nonatomic, strong) UIButton *applyButton;
@property (nonatomic, strong) UIButton *respringButton;
@end

@implementation HDTendiesWallpaperViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;

    UILayoutGuide *guide = self.view.safeAreaLayoutGuide;
    UIStackView *stack = [UIStackView new];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 12;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:guide.topAnchor constant:16],
        [stack.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor constant:-16]
    ]];

    NSString *resolvedDir = [[HDTendiesWallpaperManager sharedManager] resolvePosterBoardStorageDirectory];
    UILabel *targetLabel = [UILabel new];
    targetLabel.numberOfLines = 0;
    targetLabel.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    targetLabel.text = resolvedDir
        ? [NSString stringWithFormat:@"Цель: %@", resolvedDir]
        : @"Цель: контейнер PosterBoard не найден";
    [stack addArrangedSubview:targetLabel];

    UIButton *containerButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [containerButton setTitle:@"Указать путь / UUID PosterBoard" forState:UIControlStateNormal];
    [containerButton addTarget:self action:@selector(promptManualContainer) forControlEvents:UIControlEventTouchUpInside];
    [stack addArrangedSubview:containerButton];

    UIButton *pickButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [pickButton setTitle:@"Выбрать .tendies" forState:UIControlStateNormal];
    [pickButton addTarget:self action:@selector(pickTendiesFile) forControlEvents:UIControlEventTouchUpInside];
    [stack addArrangedSubview:pickButton];

    self.pathLabel = [UILabel new];
    self.pathLabel.numberOfLines = 0;
    self.pathLabel.font = [UIFont systemFontOfSize:13];
    self.pathLabel.text = @"Файл не выбран";
    [stack addArrangedSubview:self.pathLabel];

    self.bypassSwitch = [UISwitch new];
    self.bypassSwitch.on = NO;
    [stack addArrangedSubview:[self rowWithTitle:@"Force bypass cache (W:1)" toggle:self.bypassSwitch]];

    self.applyButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.applyButton.enabled = NO;
    if (@available(iOS 15.0, *)) {
        UIButtonConfiguration *config = [UIButtonConfiguration filledButtonConfiguration];
        config.title = @"Применить в PosterBoard";
        self.applyButton.configuration = config;
    } else {
        [self.applyButton setTitle:@"Применить в PosterBoard" forState:UIControlStateNormal];
    }
    [self.applyButton addTarget:self action:@selector(applySelected) forControlEvents:UIControlEventTouchUpInside];
    [stack addArrangedSubview:self.applyButton];

    self.respringButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.respringButton setTitle:@"Респринг (обновить PosterBoard)" forState:UIControlStateNormal];
    [self.respringButton addTarget:self action:@selector(triggerRespring) forControlEvents:UIControlEventTouchUpInside];
    [stack addArrangedSubview:self.respringButton];

    self.statusLabel = [UILabel new];
    self.statusLabel.numberOfLines = 0;
    self.statusLabel.font = [UIFont systemFontOfSize:13];
    self.statusLabel.textColor = UIColor.secondaryLabelColor;
    self.statusLabel.text = @"Готово";
    [stack addArrangedSubview:self.statusLabel];
}

- (UIView *)rowWithTitle:(NSString *)title toggle:(UISwitch *)toggle {
    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentCenter;
    UILabel *label = [UILabel new];
    label.text = title;
    label.numberOfLines = 0;
    [row addArrangedSubview:label];
    [row addArrangedSubview:toggle];
    return row;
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
        self.applyButton.enabled = NO;
        self.statusLabel.text = error.localizedDescription ?: @"Некорректный пакет .tendies";
        return;
    }

    self.selectedURL = url;
    self.pathLabel.text = url.lastPathComponent;
    self.applyButton.enabled = YES;
    self.statusLabel.text = @"Пакет проверен";
}

- (void)promptManualContainer {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Контейнер PosterBoard"
                                                                  message:@"Введите UUID контейнера или полный путь к нему"
                                                           preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField * _Nonnull textField) {
        textField.placeholder = @"UUID или /var/mobile/Containers/Data/Application/...";
        textField.text = [HDTendiesWallpaperManager sharedManager].posterBoardContainerPath;
        textField.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];

    [alert addAction:[UIAlertAction actionWithTitle:@"Сбросить" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        [[HDTendiesWallpaperManager sharedManager] clearManualContainerOverride];
        [self refreshTargetLabel];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Сохранить" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *value = alert.textFields.firstObject.text ?: @"";
        [[HDTendiesWallpaperManager sharedManager] setManualContainerPathOrUUID:value];
        [self refreshTargetLabel];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)refreshTargetLabel {
    NSString *resolvedDir = [[HDTendiesWallpaperManager sharedManager] resolvePosterBoardStorageDirectory];
    self.pathLabel.text = resolvedDir
        ? [NSString stringWithFormat:@"Цель: %@", resolvedDir]
        : @"Цель: контейнер PosterBoard не найден";
}

- (void)applySelected {
    if (!self.selectedURL) return;
    self.applyButton.enabled = NO;
    self.statusLabel.text = @"Запись в PosterBoard...";

    [[HDTendiesWallpaperManager sharedManager] applyTendiesPackageAtURL:self.selectedURL
                                                     forceBypassCache:self.bypassSwitch.isOn
                                                           completion:^(BOOL success, NSString * _Nullable errorMessage) {
        self.applyButton.enabled = YES;
        self.statusLabel.text = success ? @"Записано. Выполните респринг." : (errorMessage ?: @"Ошибка применения");
    }];
}

- (void)triggerRespring {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Респринг"
                                                                  message:@"Перезапустить оболочку для применения обоев?"
                                                           preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];

    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Респринг"
                                              style:UIAlertActionStyleDestructive
                                            handler:^(__unused UIAlertAction *action) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;

        strongSelf.statusLabel.text = @"Выполняется респринг...";

        // Отменяемый таймер на случай, если респринг не перезапустил процесс за 5 секунд
        __block dispatch_block_t resetBlock = dispatch_block_create(0, ^{
            __strong typeof(weakSelf) timerSelf = weakSelf;
            if (!timerSelf) return;
            timerSelf.statusLabel.text = @"Респринг не сработал за 5 сек (проверьте логи).";
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(),
                       resetBlock);

        [[HDTendiesWallpaperManager sharedManager] respringWithCompletion:^(BOOL success, NSString * _Nullable errorMessage) {
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) innerSelf = weakSelf;
                if (!innerSelf) return;

                if (!success) {
                    // Если пришёл явный отказ — отменяем таймер и сразу показываем ошибку
                    if (resetBlock) {
                        dispatch_block_cancel(resetBlock);
                        resetBlock = nil;
                    }
                    innerSelf.statusLabel.text = errorMessage.length > 0 ? errorMessage : @"Респринг не выполнен.";
                    return;
                }

                // При success оставляем таймер активным: если через 5 сек процесс жив, статус обновится
                innerSelf.statusLabel.text = @"Триггер респринга отправлен (ожидание 5 сек)...";
            });
        }];
    }]];

    [self presentViewController:alert animated:YES completion:nil];
}


@end
