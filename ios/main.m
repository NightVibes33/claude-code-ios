#import <UIKit/UIKit.h>
#import <Security/Security.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <unistd.h>
#import <stdlib.h>
#import <string.h>
extern int node_start(int argc, char *argv[]);

static NSString *const Service = @"com.nightvibes33.claudecode.local";
static NSDictionary *KeyQuery(void) {
    return @{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,
             (__bridge id)kSecAttrService:Service,
             (__bridge id)kSecAttrAccount:@"anthropic"};
}
static NSString *LoadKey(void) {
    NSMutableDictionary *q=[KeyQuery() mutableCopy];
    q[(__bridge id)kSecReturnData]=@YES;
    CFTypeRef data=NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)q,&data)!=errSecSuccess) return @"";
    return [[NSString alloc] initWithData:CFBridgingRelease(data) encoding:NSUTF8StringEncoding] ?: @"";
}
static OSStatus SaveKey(NSString *key) {
    NSDictionary *q=KeyQuery();
    OSStatus status=SecItemDelete((__bridge CFDictionaryRef)q);
    if (status!=errSecSuccess && status!=errSecItemNotFound) return status;
    if (!key.length) return errSecSuccess;
    NSMutableDictionary *item=[q mutableCopy];
    item[(__bridge id)kSecValueData]=[key dataUsingEncoding:NSUTF8StringEncoding];
    item[(__bridge id)kSecAttrAccessible]=(__bridge id)kSecAttrAccessibleWhenUnlockedThisDeviceOnly;
    return SecItemAdd((__bridge CFDictionaryRef)item,NULL);
}
@interface Console : UIViewController <UIDocumentPickerDelegate>
@property UITextView *output;
@property UITextField *prompt;
@property UIButton *runButton;
@property NSURL *workspace;
@property BOOL started;
@end
@implementation Console
- (void)append:(NSString *)s {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.output.text=[self.output.text stringByAppendingString:s ?: @""];
        if (self.output.text.length>150000) self.output.text=[self.output.text substringFromIndex:self.output.text.length-120000];
        if(self.output.text.length) [self.output scrollRangeToVisible:NSMakeRange(self.output.text.length-1,1)];
    });
}
- (UIButton *)button:(NSString *)title action:(SEL)action {
    UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor=UIColor.systemBackgroundColor;
    self.workspace=[[[NSFileManager defaultManager] URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject URLByAppendingPathComponent:@"Workspace" isDirectory:YES];
    NSError *error=nil;
    [[NSFileManager defaultManager] createDirectoryAtURL:self.workspace withIntermediateDirectories:YES attributes:nil error:&error];
    UILabel *heading=[UILabel new];
    heading.text=@"Claude Code • Local";
    heading.font=[UIFont preferredFontForTextStyle:UIFontTextStyleTitle1];
    UILabel *detail=[UILabel new];
    detail.text=@"Original CLI 2.1.19 · Experimental in-process runtime";
    detail.numberOfLines=0;
    detail.font=[UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    detail.textColor=UIColor.secondaryLabelColor;
    UIStackView *actions=[[UIStackView alloc] initWithArrangedSubviews:@[[self button:@"API key" action:@selector(auth)], [self button:@"Import files" action:@selector(importFiles)], [self button:@"Runtime test" action:@selector(testRuntime)]]];
    actions.distribution=UIStackViewDistributionFillEqually;
    self.output=[UITextView new];
    self.output.editable=NO;
    self.output.font=[UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightRegular];
    self.output.backgroundColor=UIColor.secondarySystemBackgroundColor;
    self.output.layer.cornerRadius=12;
    self.output.text=@"Local workspace: Documents/Workspace\nImport your own project files or use Files to manage the workspace.\nRuntime test checks Node only. Run prompt invokes the original CLI once; interactive shell is not supported.\n";
    if(error) [self append:[NSString stringWithFormat:@"Workspace error: %@\n",error.localizedDescription]];
    self.prompt=[UITextField new];
    self.prompt.placeholder=@"Ask Claude Code…";
    self.prompt.borderStyle=UITextBorderStyleRoundedRect;
    self.prompt.autocorrectionType=UITextAutocorrectionTypeNo;
    self.runButton=[self button:@"Run prompt" action:@selector(runPrompt)];
    UIStackView *entry=[[UIStackView alloc] initWithArrangedSubviews:@[self.prompt,self.runButton]];
    entry.spacing=8;
    [self.runButton setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *stack=[[UIStackView alloc] initWithArrangedSubviews:@[heading,detail,actions,self.output,entry]];
    stack.axis=UILayoutConstraintAxisVertical;
    stack.spacing=12;
    stack.translatesAutoresizingMaskIntoConstraints=NO;
    [self.view addSubview:stack];
    UILayoutGuide *safe=self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [stack.topAnchor constraintEqualToAnchor:safe.topAnchor constant:16],
        [stack.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor constant:-12],
        [self.output.heightAnchor constraintGreaterThanOrEqualToConstant:100]
    ]];
}
- (void)auth {
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Anthropic API key" message:@"Stored locally in Keychain. Leave blank and save to remove it. API usage is billed separately from a subscription." preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f){f.secureTextEntry=YES; f.placeholder=@"sk-ant-…"; f.autocapitalizationType=UITextAutocapitalizationTypeNone;}];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){
        NSString *key=[a.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
        OSStatus s=SaveKey(key);
        [self append:s==errSecSuccess?@"Keychain updated.\n":[NSString stringWithFormat:@"Keychain error: %d\n",(int)s]];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)importFiles {
    if(self.started) { [self append:@"Restart before importing files.\n"]; return; }
    UIDocumentPickerViewController *p=[[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeItem] asCopy:YES];
    p.allowsMultipleSelection=YES;
    p.delegate=self;
    [self presentViewController:p animated:YES completion:nil];
}
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    for(NSURL *u in urls) {
        BOOL scoped=[u startAccessingSecurityScopedResource];
        NSError *e=nil;
        NSURL *dest=[self.workspace URLByAppendingPathComponent:u.lastPathComponent];
        BOOL copied=[[NSFileManager defaultManager] copyItemAtURL:u toURL:dest error:&e];
        if(scoped) [u stopAccessingSecurityScopedResource];
        [self append:copied?[NSString stringWithFormat:@"Imported %@\n",u.lastPathComponent]:[NSString stringWithFormat:@"Import failed: %@\n",e.localizedDescription]];
    }
}
- (void)testRuntime { [self launch:nil test:YES]; }
- (void)runPrompt {
    NSString *p=[self.prompt.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if(!p.length){[self append:@"Enter a prompt first.\n"];return;}
    if(!LoadKey().length){[self append:@"Set an Anthropic API key first.\n"];return;}
    [self.prompt resignFirstResponder];
    [self launch:p test:NO];
}
- (void)launch:(NSString *)prompt test:(BOOL)test {
    if(self.started){[self append:@"Node is single-use per process. Reopen the app for another run.\n"];return;}
    NSString *runtime=[NSBundle.mainBundle.resourcePath stringByAppendingPathComponent:@"Runtime"];
    NSString *cli=[runtime stringByAppendingPathComponent:@"node_modules/@anthropic-ai/claude-code/cli.js"];
    NSString *shim=[runtime stringByAppendingPathComponent:@"segmenter-shim.js"];
    if(!test && ![[NSFileManager defaultManager] fileExistsAtPath:cli]){[self append:@"Original CLI missing from bundle.\n"];return;}
    int fds[2]; if(pipe(fds)!=0){[self append:@"Cannot create output pipe.\n"];return;}
    int oldOut=dup(STDOUT_FILENO),oldErr=dup(STDERR_FILENO);
    if(oldOut<0 || oldErr<0){if(oldOut>=0)close(oldOut);if(oldErr>=0)close(oldErr);close(fds[0]);close(fds[1]);[self append:@"Cannot duplicate output descriptors.\n"];return;}
    fflush(NULL);
    if(dup2(fds[1],STDOUT_FILENO)<0 || dup2(fds[1],STDERR_FILENO)<0){
        dup2(oldOut,STDOUT_FILENO);dup2(oldErr,STDERR_FILENO);close(oldOut);close(oldErr);close(fds[0]);close(fds[1]);[self append:@"Cannot redirect output.\n"];return;
    }
    close(fds[1]);
    self.started=YES; self.runButton.enabled=NO;
    [self append:test?@"Starting Node runtime test…\n":@"Starting original CLI in print mode…\n"];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
        @autoreleasepool {
            NSFileHandle *handle=[[NSFileHandle alloc] initWithFileDescriptor:fds[0] closeOnDealloc:YES];
            NSMutableData *pending=[NSMutableData data];
            for(;;){
                NSData *data=[handle availableData]; if(!data.length)break;
                [pending appendData:data];
                NSString *str=[[NSString alloc] initWithData:pending encoding:NSUTF8StringEncoding];
                if(str){[self append:str];[pending setLength:0];}
                else if(pending.length>8192){[self append:@"[Non-UTF8 output]\n"];[pending setLength:0];}
            }
            [handle closeFile];
        }
    });
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        @autoreleasepool {
            NSString *home=[self.workspace.path stringByDeletingLastPathComponent];
            setenv("HOME",home.UTF8String,1);setenv("TMPDIR",NSTemporaryDirectory().UTF8String,1);
            setenv("NO_COLOR","1",1);setenv("UV_THREADPOOL_SIZE","1",1);
            setenv("DISABLE_AUTOUPDATER","1",1);
            NSString *key=LoadKey();if(key.length)setenv("ANTHROPIC_API_KEY",key.UTF8String,1);
            if(chdir(self.workspace.fileSystemRepresentation)!=0){[self append:@"Cannot open workspace.\n"];dup2(oldOut,STDOUT_FILENO);dup2(oldErr,STDERR_FILENO);close(oldOut);close(oldErr);return;}
            NSMutableArray<NSString *> *args=[NSMutableArray arrayWithArray:@[@"node",@"--jitless"]];
            if(test)[args addObjectsFromArray:@[@"-e",@"console.log('Node runtime:', process.version, process.platform, process.arch); console.log('Workspace:', process.cwd())"]];
            else {
                if([[NSFileManager defaultManager] fileExistsAtPath:shim])[args addObjectsFromArray:@[@"-r",shim]];
                [args addObjectsFromArray:@[cli,@"--print",prompt]];
            }
            int argc=(int)args.count;char **argv=calloc((size_t)argc+1,sizeof(char *));
            for(int i=0;i<argc;i++)argv[i]=strdup(args[i].UTF8String);
            int code=node_start(argc,argv);
            fflush(NULL);dup2(oldOut,STDOUT_FILENO);dup2(oldErr,STDERR_FILENO);close(oldOut);close(oldErr);
            unsetenv("ANTHROPIC_API_KEY");
            for(int i=0;i<argc;i++)free(argv[i]);free(argv);
            [self append:[NSString stringWithFormat:@"\nRuntime returned %d. Reopen app for another run.\n",code]];
        }
    });
}
@end
@interface Delegate : UIResponder <UIApplicationDelegate>
@property(strong,nonatomic) UIWindow *window;
@end
@implementation Delegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window=[[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController=[Console new];[self.window makeKeyAndVisible];return YES;
}
@end
int main(int argc,char *argv[]){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(Delegate.class));}}
