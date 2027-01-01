#import <UIKit/UIKit.h>
#import <MobileCoreServices/MobileCoreServices.h>
#import "GoogleAIManager.h"
#import "LoginViewController.h"

@interface ChatMessage : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy) NSString *attachmentName;
@property (nonatomic, assign) BOOL isUser;
@end
@implementation ChatMessage
@end

@interface ChatViewController : UIViewController <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate, UIDocumentPickerDelegate>

@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSMutableArray<ChatMessage *> *messages;

// Thanh nhập liệu dưới đáy
@property (nonatomic, strong) UIView *inputBar;
@property (nonatomic, strong) NSLayoutConstraint *inputBarBottomConstraint;
@property (nonatomic, strong) UITextField *textField;
@property (nonatomic, strong) UIButton *attachButton;
@property (nonatomic, strong) UIButton *sendButton;

// Thanh xem trước tệp đính kèm
@property (nonatomic, strong) UIView *previewBar;
@property (nonatomic, strong) UILabel *previewLabel;
@property (nonatomic, strong) NSLayoutConstraint *previewHeightConstraint;

// Dữ liệu tệp đang chọn
@property (nonatomic, strong) NSData *pendingFileData;
@property (nonatomic, copy) NSString *pendingFileName;
@property (nonatomic, copy) NSString *pendingMimeType;

@end

@implementation ChatViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Google AI";
    self.view.backgroundColor = [UIColor colorWithRed:0.08 green:0.08 blue:0.09 alpha:1.0];
    self.messages = [NSMutableArray array];
    
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Đăng nhập" style:UIBarButtonItemStylePlain target:self action:@selector(openLogin)];
    
    [self setupUI];
    [self registerKeyboardNotifications];
    
    // Thay link Raw GitHub config.json của bạn vào đây
   NSString *githubRawConfig = @"https://raw.githubusercontent.com/huynhsang0603/chat-ai/main/config.json";

    [[GoogleAIManager sharedManager] loadConfigFromGitHub:githubRawConfig completion:^(BOOL success) {
      if (!success) {
    self.navigationItem.rightBarButtonItem.title = @"Đăng nhập";
    [self appendMessage:@"Chưa kết nối được Google AI. Hãy bấm 'Đăng nhập' ở góc trên." attachment:nil isUser:NO];
} else {
    self.navigationItem.rightBarButtonItem.title = @"Đổi TK";
    [self appendMessage:@"Đã sẵn sàng! Bạn có thể nhắn tin hoặc gửi ảnh/tệp." attachment:nil isUser:NO];
}

    }];
}

- (void)setupUI {
    // 1. Bảng hiển thị tin nhắn (UITableView thuần tiết kiệm RAM)
    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.backgroundColor = [UIColor clearColor];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.estimatedRowHeight = 60.0;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    [self.view addSubview:self.tableView];
    
    // 2. Thanh xem trước tệp đính kèm
    self.previewBar = [[UIView alloc] init];
    self.previewBar.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewBar.backgroundColor = [UIColor colorWithRed:0.15 green:0.16 blue:0.18 alpha:1.0];
    self.previewBar.clipsToBounds = YES;
    [self.view addSubview:self.previewBar];
    
    self.previewLabel = [[UILabel alloc] init];
    self.previewLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewLabel.textColor = [UIColor colorWithRed:0.3 green:0.85 blue:0.5 alpha:1.0];
    self.previewLabel.font = [UIFont systemFontOfSize:13];
    [self.previewBar addSubview:self.previewLabel];
    
    UIButton *clearFileBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    clearFileBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [clearFileBtn setTitle:@"✕" forState:UIControlStateNormal];
    [clearFileBtn setTitleColor:[UIColor lightGrayColor] forState:UIControlStateNormal];
    [clearFileBtn addTarget:self action:@selector(clearAttachment) forControlEvents:UIControlEventTouchUpInside];
    [self.previewBar addSubview:clearFileBtn];
    
    // 3. Thanh nhập liệu dưới cùng
    self.inputBar = [[UIView alloc] init];
    self.inputBar.translatesAutoresizingMaskIntoConstraints = NO;
    self.inputBar.backgroundColor = [UIColor colorWithRed:0.12 green:0.12 blue:0.14 alpha:1.0];
    [self.view addSubview:self.inputBar];
    
    self.attachButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.attachButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.attachButton setTitle:@"+" forState:UIControlStateNormal];
    self.attachButton.titleLabel.font = [UIFont boldSystemFontOfSize:24];
    [self.attachButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [self.attachButton addTarget:self action:@selector(showAttachmentMenu) forControlEvents:UIControlEventTouchUpInside];
    [self.inputBar addSubview:self.attachButton];
    
    self.textField = [[UITextField alloc] init];
    self.textField.translatesAutoresizingMaskIntoConstraints = NO;
    self.textField.backgroundColor = [UIColor colorWithRed:0.20 green:0.20 blue:0.22 alpha:1.0];
    self.textField.textColor = [UIColor whiteColor];
    self.textField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:@"Hỏi Google AI..." attributes:@{NSForegroundColorAttributeName: [UIColor grayColor]}];
    self.textField.layer.cornerRadius = 18.0;
    self.textField.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 12, 36)];
    self.textField.leftViewMode = UITextFieldViewModeAlways;
    self.textField.delegate = self;
    [self.inputBar addSubview:self.textField];
    
    self.sendButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.sendButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.sendButton setTitle:@"Gửi" forState:UIControlStateNormal];
    self.sendButton.titleLabel.font = [UIFont boldSystemFontOfSize:15];
    [self.sendButton setTitleColor:[UIColor colorWithRed:0.25 green:0.65 blue:1.0 alpha:1.0] forState:UIControlStateNormal];
    [self.sendButton addTarget:self action:@selector(sendTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.inputBar addSubview:self.sendButton];
    
    // Ràng buộc Auto Layout tương thích iOS 10
    self.inputBarBottomConstraint = [self.inputBar.bottomAnchor constraintEqualToAnchor:self.bottomLayoutGuide.topAnchor];
    self.previewHeightConstraint = [self.previewBar.heightAnchor constraintEqualToConstant:0];
    
    [NSLayoutConstraint activateConstraints:@[
        [self.tableView.topAnchor constraintEqualToAnchor:self.topLayoutGuide.bottomAnchor],
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.tableView.bottomAnchor constraintEqualToAnchor:self.previewBar.topAnchor],
        
        [self.previewBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.previewBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.previewBar.bottomAnchor constraintEqualToAnchor:self.inputBar.topAnchor],
        self.previewHeightConstraint,
        
        [self.previewLabel.leadingAnchor constraintEqualToAnchor:self.previewBar.leadingAnchor constant:14],
        [self.previewLabel.centerYAnchor constraintEqualToAnchor:self.previewBar.centerYAnchor],
        [clearFileBtn.trailingAnchor constraintEqualToAnchor:self.previewBar.trailingAnchor constant:-12],
        [clearFileBtn.centerYAnchor constraintEqualToAnchor:self.previewBar.centerYAnchor],
        [clearFileBtn.widthAnchor constraintEqualToConstant:30],
        
        [self.inputBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.inputBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        self.inputBarBottomConstraint,
        [self.inputBar.heightAnchor constraintEqualToConstant:50],
        
        [self.attachButton.leadingAnchor constraintEqualToAnchor:self.inputBar.leadingAnchor constant:8],
        [self.attachButton.centerYAnchor constraintEqualToAnchor:self.inputBar.centerYAnchor],
        [self.attachButton.widthAnchor constraintEqualToConstant:36],
        
        [self.textField.leadingAnchor constraintEqualToAnchor:self.attachButton.trailingAnchor constant:6],
        [self.textField.centerYAnchor constraintEqualToAnchor:self.inputBar.centerYAnchor],
        [self.textField.heightAnchor constraintEqualToConstant:36],
        
        [self.sendButton.leadingAnchor constraintEqualToAnchor:self.textField.trailingAnchor constant:8],
        [self.sendButton.trailingAnchor constraintEqualToAnchor:self.inputBar.trailingAnchor constant:-10],
        [self.sendButton.centerYAnchor constraintEqualToAnchor:self.inputBar.centerYAnchor],
        [self.sendButton.widthAnchor constraintEqualToConstant:44]
    ]];
}

#pragma mark - Chọn Ảnh & Tệp

- (void)showAttachmentMenu {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Đính kèm vào tin nhắn"
                                                                   message:nil
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    
    // Tùy chọn 1: Chọn ảnh từ thư viện
    [sheet addAction:[UIAlertAction actionWithTitle:@"Chọn Ảnh từ Thư viện"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
        UIImagePickerController *picker = [[UIImagePickerController alloc] init];
        picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
        picker.delegate = self;
        [self presentViewController:picker animated:YES completion:nil];
    }]];
    
    // Tùy chọn 2: Chọn tệp tài liệu
    [sheet addAction:[UIAlertAction actionWithTitle:@"Chọn Tệp (PDF, TXT, Code...)"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
              NSArray *types = @[
            @"public.data",
            @"public.content",
            @"public.text",
            @"com.adobe.pdf"
        ];

        UIDocumentPickerViewController *docPicker = [[UIDocumentPickerViewController alloc] initWithDocumentTypes:types
                                                                                                           inMode:UIDocumentPickerModeImport];
        docPicker.delegate = self;
        [self presentViewController:docPicker animated:YES completion:nil];
    }]];
    
    [sheet addAction:[UIAlertAction actionWithTitle:@"Hủy"
                                              style:UIAlertActionStyleCancel
                                            handler:nil]];
    
    // Hỗ trợ hiển thị Popover trên iPad iOS 10 để tránh crash
    sheet.popoverPresentationController.sourceView = self.attachButton;
    sheet.popoverPresentationController.sourceRect = self.attachButton.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

// Xử lý sau khi chọn Ảnh (tự động thu nhỏ tối đa 1024px & nén JPEG để nhẹ RAM iOS 10)
- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary<NSString *,id> *)info {
    [picker dismissViewControllerAnimated:YES completion:nil];
    
    @autoreleasepool {
        UIImage *rawImage = info[UIImagePickerControllerOriginalImage];
        if (!rawImage) return;
        
        CGFloat maxDim = 1024.0;
        CGSize newSize = rawImage.size;
        if (newSize.width > maxDim || newSize.height > maxDim) {
            CGFloat ratio = MIN(maxDim / newSize.width, maxDim / newSize.height);
            newSize = CGSizeMake(roundf(newSize.width * ratio), roundf(newSize.height * ratio));
        }
        
        UIGraphicsBeginImageContextWithOptions(newSize, YES, 1.0);
        [rawImage drawInRect:CGRectMake(0, 0, newSize.width, newSize.height)];
        UIImage *resizedImage = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        
        self.pendingFileData = UIImageJPEGRepresentation(resizedImage, 0.75);
        self.pendingFileName = @"image.jpg";
        
        NSString *previewText = [NSString stringWithFormat:@"🖼 Đã chọn ảnh (%.0f KB)", self.pendingFileData.length / 1024.0];
        [self updateAttachmentPreview:previewText];
    }
}

// Xử lý sau khi chọn Tệp tài liệu
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentAtURL:(NSURL *)url {
    @autoreleasepool {
        NSData *data = [NSData dataWithContentsOfURL:url];
        if (!data) return;
        
        // Giới hạn dung lượng tệp tối đa 5MB để bảo vệ RAM thiết bị 32-bit
        if (data.length > 5 * 1024 * 1024) {
            [self appendMessage:@"⚠️ Tệp quá lớn (vui lòng chọn tệp dưới 5MB để tránh tràn RAM)." attachment:nil isUser:NO];
            return;
        }
        
        self.pendingFileData = data;
        self.pendingFileName = url.lastPathComponent;
        
        NSString *previewText = [NSString stringWithFormat:@"📄 %@ (%.0f KB)", self.pendingFileName, data.length / 1024.0];
        [self updateAttachmentPreview:previewText];
    }
}

- (void)updateAttachmentPreview:(NSString *)title {
    self.previewLabel.text = title;
    self.previewHeightConstraint.constant = 32;
    [UIView animateWithDuration:0.2 animations:^{
        [self.view layoutIfNeeded];
    }];
}

- (void)clearAttachment {
    self.pendingFileData = nil;
    self.pendingFileName = nil;
    self.previewHeightConstraint.constant = 0;
    [UIView animateWithDuration:0.2 animations:^{
        [self.view layoutIfNeeded];
    }];
}

#pragma mark - Gửi tin nhắn & Hiển thị

- (void)sendTapped {
    NSString *text = [self.textField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (text.length == 0 && !self.pendingFileData) return;
    if (text.length == 0) text = @"Phân tích tệp/ảnh này giúp tôi.";
    
    NSData *fileToSend = self.pendingFileData;
    NSString *nameToSend = self.pendingFileName;
    
    [self appendMessage:text attachment:nameToSend isUser:YES];
    self.textField.text = @"";
    [self clearAttachment];
    
    self.sendButton.enabled = NO;
    [[GoogleAIManager sharedManager] sendMessage:text
                                      attachment:fileToSend
                                        fileName:nameToSend
                                      completion:^(NSString *reply, NSError *error) {
        self.sendButton.enabled = YES;
        if (reply) {
            [self appendMessage:reply attachment:nil isUser:NO];
        } else {
            NSString *errText = [NSString stringWithFormat:@"❌ Lỗi: %@", error.localizedDescription];
            [self appendMessage:errText attachment:nil isUser:NO];
        }
    }];
}

- (void)appendMessage:(NSString *)text attachment:(NSString *)attachment isUser:(BOOL)isUser {
    ChatMessage *msg = [[ChatMessage alloc] init];
    msg.text = text;
    msg.attachmentName = attachment;
    msg.isUser = isUser;
    [self.messages addObject:msg];
    
    NSIndexPath *idx = [NSIndexPath indexPathForRow:self.messages.count - 1 inSection:0];
    [self.tableView insertRowsAtIndexPaths:@[idx] withRowAnimation:UITableViewRowAnimationFade];
    [self.tableView scrollToRowAtIndexPath:idx atScrollPosition:UITableViewScrollPositionBottom animated:YES];
}

#pragma mark - UITableViewDataSource

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.messages.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cellId = @"ChatCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cellId];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cellId];
        cell.backgroundColor = [UIColor clearColor];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.numberOfLines = 0;
        cell.textLabel.font = [UIFont systemFontOfSize:15];
        cell.detailTextLabel.font = [UIFont italicSystemFontOfSize:12];
        cell.detailTextLabel.textColor = [UIColor colorWithRed:0.4 green:0.85 blue:0.6 alpha:1.0];
    }
    
    ChatMessage *msg = self.messages[indexPath.row];
    cell.textLabel.text = msg.text;
    cell.detailTextLabel.text = msg.attachmentName ? [NSString stringWithFormat:@"📎 Đính kèm: %@", msg.attachmentName] : nil;
    
    if (msg.isUser) {
        cell.textLabel.textColor = [UIColor colorWithRed:0.45 green:0.78 blue:1.0 alpha:1.0];
        cell.textLabel.textAlignment = NSTextAlignmentRight;
        cell.detailTextLabel.textAlignment = NSTextAlignmentRight;
    } else {
        cell.textLabel.textColor = [UIColor colorWithWhite:0.92 alpha:1.0];
        cell.textLabel.textAlignment = NSTextAlignmentLeft;
        cell.detailTextLabel.textAlignment = NSTextAlignmentLeft;
    }
    return cell;
}

#pragma mark - Bàn phím & Đăng nhập

- (void)openLogin {
    LoginViewController *loginVC = [[LoginViewController alloc] init];
    loginVC.onLoginSuccess = ^(NSString *cookieHeader) {
        NSString *githubRawConfig = @"https://raw.githubusercontent.com/huynhsang0603/chat-ai/main/config.json";
        [[GoogleAIManager sharedManager] loadConfigFromGitHub:githubRawConfig completion:^(BOOL success) {
          if (success) {
    self.navigationItem.rightBarButtonItem.title = @"Đổi TK";
    [self appendMessage:@"✅ Đăng nhập và đồng bộ thành công!" attachment:nil isUser:NO];
}

        }];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:loginVC];
    [self presentViewController:nav animated:YES completion:nil];
}


- (void)registerKeyboardNotifications {
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(keyboardWillChange:)
                                                 name:UIKeyboardWillChangeFrameNotification
                                               object:nil];
}

- (void)keyboardWillChange:(NSNotification *)note {
    CGRect endFrame = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGFloat screenH = [UIScreen mainScreen].bounds.size.height;
    CGFloat offset = (endFrame.origin.y >= screenH) ? 0 : -(screenH - endFrame.origin.y);
    
    self.inputBarBottomConstraint.constant = offset;
    [UIView animateWithDuration:0.25 animations:^{
        [self.view layoutIfNeeded];
    }];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [self sendTapped];
    return YES;
}

@end
