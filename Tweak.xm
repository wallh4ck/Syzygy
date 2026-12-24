#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <MediaRemote/MediaRemote.h>
#import <notify.h>

static CFStringRef const kSyzygyPreferencesDomain = CFSTR("com.astro.syzygy");
static char const *kSyzygyReloadNotification = "com.astro.syzygy/ReloadPrefs";

static BOOL gSyzygyEnabled = YES;
static CGFloat const kSyzygyIslandWidth = 209.0;
static CGFloat const kCollapsedHeight = 30.0;
static CGFloat const kExpandedHeight = 70.0;
static CGFloat const kMediaPeekHeight = 48.0;
static CGFloat const kMediaPlayerHeight = 104.0;
static CGFloat const kCornerRadius = 22.0;
static CGFloat const kNotchOccludedHeight = 30.0;

void SyzygyRefreshNowPlaying(void);

static void SyzygyMediaEventLog(NSString *message) {
	NSLog(@"%@", message);
	@synchronized (NSFileManager.defaultManager) {
		NSString *path = @"/tmp/syzygy-media.log";
		NSFileManager *fileManager = NSFileManager.defaultManager;
		if (![fileManager fileExistsAtPath:path]) {
			[fileManager createFileAtPath:path contents:nil attributes:nil];
		}
		NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:path];
		[handle seekToEndOfFile];
		[handle writeData:[[message stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding]];
		[handle closeFile];
	}
}

typedef NS_ENUM(NSInteger, SyzygyState) {
	SyzygyStateCollapsed,
	SyzygyStateMediaPeek,
	SyzygyStateMediaPlayer,
	SyzygyStateExpanded,
	SyzygyStateCharging,
	SyzygyStateVolume
};

static UIColor *SyzygyRGBColor(CGFloat red, CGFloat green, CGFloat blue) {
	return [UIColor colorWithRed:red / 255.0 green:green / 255.0 blue:blue / 255.0 alpha:1.0];
}

static NSString *SyzygyTimeString(NSTimeInterval seconds) {
	NSInteger totalSeconds = MAX(0, (NSInteger)floor(seconds));
	return [NSString stringWithFormat:@"%ld:%02ld", (long)(totalSeconds / 60), (long)(totalSeconds % 60)];
}

@interface SyzygyOverlayViewController : UIViewController
@end

@implementation SyzygyOverlayViewController
- (BOOL)shouldAutorotate { return NO; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskPortrait; }
- (UIInterfaceOrientation)preferredInterfaceOrientationForPresentation { return UIInterfaceOrientationPortrait; }
@end

@interface NSObject (SyzygyApplicationWorkspace)
+ (id)defaultWorkspace;
- (BOOL)openApplicationWithBundleID:(NSString *)bundleIdentifier;
+ (id)sharedAVSystemController;
- (BOOL)getVolume:(float *)volume forCategory:(NSString *)category;
+ (id)sharedVolumeControl;
- (float)getMediaVolume;
@end

@interface SyzygyOverlayWindow : UIWindow <UIGestureRecognizerDelegate>
@property (nonatomic, strong) UIView *pillView;
@property (nonatomic, strong) UILabel *watermarkLabel;
@property (nonatomic, strong) UIView *peekView;
@property (nonatomic, strong) UILabel *peekLabel;
@property (nonatomic, strong) UIView *peekProgressBackground;
@property (nonatomic, strong) UIView *peekProgressFill;
@property (nonatomic, strong) UIView *playerView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *artistLabel;
@property (nonatomic, strong) UIImageView *artworkImageView;
@property (nonatomic, strong) UIButton *previousButton;
@property (nonatomic, strong) UIButton *playPauseButton;
@property (nonatomic, strong) UIButton *nextButton;
@property (nonatomic, strong) UILabel *elapsedLabel;
@property (nonatomic, strong) UILabel *durationLabel;
@property (nonatomic, strong) UIView *playerProgressBackground;
@property (nonatomic, strong) UIView *playerProgressFill;
@property (nonatomic, strong) UIView *chargingView;
@property (nonatomic, strong) UIImageView *chargingBoltImageView;
@property (nonatomic, strong) UILabel *chargingLabel;
@property (nonatomic, strong) NSTimer *chargingTimer;
@property (nonatomic, assign) SyzygyState chargingReturnState;
@property (nonatomic, strong) UIView *volumeView;
@property (nonatomic, strong) UIImageView *volumeImageView;
@property (nonatomic, strong) UILabel *volumeLabel;
@property (nonatomic, strong) UIView *volumeProgressBackground;
@property (nonatomic, strong) UIView *volumeProgressFill;
@property (nonatomic, strong) NSTimer *volumeTimer;
@property (nonatomic, assign) SyzygyState volumeReturnState;
@property (nonatomic, strong) NSTimer *mediaTimer;
@property (nonatomic, strong) NSTimer *collapseTimer;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *trackTitle;
@property (nonatomic, copy) NSString *trackIdentifier;
@property (nonatomic, copy) NSString *sourceBundleIdentifier;
@property (nonatomic, strong) NSDate *infoDate;
@property (nonatomic, assign) NSTimeInterval duration;
@property (nonatomic, assign) NSTimeInterval baseElapsed;
@property (nonatomic, assign, getter=isPlaying) BOOL playing;
@property (nonatomic, assign) BOOL manuallyDismissed;
@property (nonatomic, assign) SyzygyState state;
- (void)updateNowPlayingInfo:(NSDictionary *)info playing:(BOOL)playing;
- (void)performMediaCommand:(MRMediaRemoteCommand)command;
- (void)showChargingAnimation;
- (void)showVolume:(float)volume;
- (void)setState:(SyzygyState)state animated:(BOOL)animated;
- (void)dismissManually;
- (void)invalidate;
@end

@implementation SyzygyOverlayWindow

- (instancetype)initWithFrame:(CGRect)frame {
	self = [super initWithFrame:frame];
	if (!self) {
		return nil;
	}

	self.windowLevel = UIWindowLevelStatusBar + 1;
	self.backgroundColor = UIColor.clearColor;
	self.opaque = NO;

	UIViewController *rootViewController = [[SyzygyOverlayViewController alloc] init];
	self.rootViewController = rootViewController;
	UIView *contentView = rootViewController.view;
	contentView.backgroundColor = UIColor.clearColor;
	contentView.opaque = NO;

	_pillView = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, kSyzygyIslandWidth, kCollapsedHeight)];
	_pillView.backgroundColor = UIColor.blackColor;
	_pillView.clipsToBounds = YES;
	_pillView.layer.anchorPoint = CGPointMake(0.5, 0.0);
	_pillView.layer.cornerRadius = kCornerRadius;
	_pillView.layer.maskedCorners = kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
	[contentView addSubview:_pillView];

	_watermarkLabel = [[UILabel alloc] initWithFrame:CGRectZero];
	_watermarkLabel.userInteractionEnabled = NO;
	UIColor *watermarkColor = [UIColor colorWithWhite:1.0 alpha:0.39];
	NSMutableAttributedString *watermark = [[NSMutableAttributedString alloc] initWithString:@"✦ASTRO RnD" attributes:@{
		NSForegroundColorAttributeName: watermarkColor
	}];
	[watermark addAttributes:@{
		NSFontAttributeName: [UIFont systemFontOfSize:11.0 weight:UIFontWeightRegular],
		NSKernAttributeName: @7.0
	} range:NSMakeRange(0, 1)];
	UIFont *watermarkTextFont = [UIFont italicSystemFontOfSize:10.0];
	UIFontDescriptor *watermarkFontDescriptor = [watermarkTextFont.fontDescriptor fontDescriptorWithSymbolicTraits:UIFontDescriptorTraitItalic | UIFontDescriptorTraitBold];
	watermarkTextFont = [UIFont fontWithDescriptor:watermarkFontDescriptor size:10.0];
	[watermark addAttribute:NSFontAttributeName value:watermarkTextFont range:NSMakeRange(1, watermark.length - 1)];
	_watermarkLabel.attributedText = watermark;
	[_pillView addSubview:_watermarkLabel];

	UIColor *primaryColor = SyzygyRGBColor(0xc9, 0xd1, 0xd9);
	UIColor *secondaryColor = SyzygyRGBColor(0x8b, 0x94, 0x9e);
	UIColor *accentColor = SyzygyRGBColor(0x79, 0xc0, 0xff);
	UIColor *progressBackgroundColor = UIColor.blackColor;

	_peekView = [[UIView alloc] initWithFrame:CGRectZero];
	_peekView.userInteractionEnabled = NO;
	_peekView.hidden = YES;
	[_pillView addSubview:_peekView];

	_peekLabel = [[UILabel alloc] initWithFrame:CGRectZero];
	_peekLabel.font = [UIFont systemFontOfSize:8.7 weight:UIFontWeightRegular];
	_peekLabel.textColor = primaryColor;
	_peekLabel.textAlignment = NSTextAlignmentCenter;
	_peekLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
	[_peekView addSubview:_peekLabel];

	_peekProgressBackground = [[UIView alloc] initWithFrame:CGRectZero];
	_peekProgressBackground.backgroundColor = progressBackgroundColor;
	[_peekView addSubview:_peekProgressBackground];
	_peekProgressFill = [[UIView alloc] initWithFrame:CGRectZero];
	_peekProgressFill.backgroundColor = accentColor;
	[_peekProgressBackground addSubview:_peekProgressFill];

	_playerView = [[UIView alloc] initWithFrame:CGRectZero];
	_playerView.hidden = YES;
	[_pillView addSubview:_playerView];

	_titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
	_titleLabel.font = [UIFont systemFontOfSize:10.0 weight:UIFontWeightBold];
	_titleLabel.textColor = primaryColor;
	_titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
	[_playerView addSubview:_titleLabel];

	_artistLabel = [[UILabel alloc] initWithFrame:CGRectZero];
	_artistLabel.font = [UIFont systemFontOfSize:8.7 weight:UIFontWeightRegular];
	_artistLabel.textColor = secondaryColor;
	_artistLabel.lineBreakMode = NSLineBreakByTruncatingTail;
	[_playerView addSubview:_artistLabel];

	_artworkImageView = [[UIImageView alloc] initWithFrame:CGRectZero];
	_artworkImageView.backgroundColor = SyzygyRGBColor(0x0a, 0x25, 0x40);
	_artworkImageView.contentMode = UIViewContentModeScaleAspectFill;
	_artworkImageView.clipsToBounds = YES;
	_artworkImageView.layer.cornerRadius = 8.0;
	_artworkImageView.userInteractionEnabled = YES;
	[_playerView addSubview:_artworkImageView];
	UITapGestureRecognizer *artworkTapGesture = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleArtworkTap:)];
	[_artworkImageView addGestureRecognizer:artworkTapGesture];

	_previousButton = [self mediaButtonWithSystemImageNamed:@"backward.fill" pointSize:14.0 tag:MRMediaRemoteCommandPreviousTrack];
	_playPauseButton = [self mediaButtonWithSystemImageNamed:@"play.fill" pointSize:18.0 tag:MRMediaRemoteCommandTogglePlayPause];
	_nextButton = [self mediaButtonWithSystemImageNamed:@"forward.fill" pointSize:14.0 tag:MRMediaRemoteCommandNextTrack];

	_elapsedLabel = [[UILabel alloc] initWithFrame:CGRectZero];
	_elapsedLabel.font = [UIFont monospacedDigitSystemFontOfSize:8.7 weight:UIFontWeightRegular];
	_elapsedLabel.textColor = secondaryColor;
	[_playerView addSubview:_elapsedLabel];

	_durationLabel = [[UILabel alloc] initWithFrame:CGRectZero];
	_durationLabel.font = _elapsedLabel.font;
	_durationLabel.textColor = secondaryColor;
	_durationLabel.textAlignment = NSTextAlignmentRight;
	[_playerView addSubview:_durationLabel];

	_playerProgressBackground = [[UIView alloc] initWithFrame:CGRectZero];
	_playerProgressBackground.backgroundColor = progressBackgroundColor;
	[_playerView addSubview:_playerProgressBackground];
	_playerProgressFill = [[UIView alloc] initWithFrame:CGRectZero];
	_playerProgressFill.backgroundColor = accentColor;
	[_playerProgressBackground addSubview:_playerProgressFill];

	_chargingView = [[UIView alloc] initWithFrame:CGRectZero];
	_chargingView.userInteractionEnabled = NO;
	_chargingView.hidden = YES;
	[_pillView addSubview:_chargingView];
	_chargingBoltImageView = [[UIImageView alloc] initWithFrame:CGRectZero];
	_chargingBoltImageView.tintColor = SyzygyRGBColor(0x30, 0xd1, 0x58);
	_chargingBoltImageView.contentMode = UIViewContentModeScaleAspectFit;
	UIImageSymbolConfiguration *chargingConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:14.0 weight:UIImageSymbolWeightBold];
	_chargingBoltImageView.image = [UIImage systemImageNamed:@"bolt.fill" withConfiguration:chargingConfiguration];
	[_chargingView addSubview:_chargingBoltImageView];
	_chargingLabel = [[UILabel alloc] initWithFrame:CGRectZero];
	_chargingLabel.font = [UIFont monospacedDigitSystemFontOfSize:12.0 weight:UIFontWeightBold];
	_chargingLabel.textColor = SyzygyRGBColor(0x30, 0xd1, 0x58);
	[_chargingView addSubview:_chargingLabel];

	_volumeView = [[UIView alloc] initWithFrame:CGRectZero];
	_volumeView.userInteractionEnabled = NO;
	_volumeView.hidden = YES;
	[_pillView addSubview:_volumeView];
	_volumeImageView = [[UIImageView alloc] initWithFrame:CGRectZero];
	_volumeImageView.tintColor = UIColor.whiteColor;
	_volumeImageView.contentMode = UIViewContentModeScaleAspectFit;
	[_volumeView addSubview:_volumeImageView];
	_volumeLabel = [[UILabel alloc] initWithFrame:CGRectZero];
	_volumeLabel.font = [UIFont monospacedDigitSystemFontOfSize:11.0 weight:UIFontWeightSemibold];
	_volumeLabel.textColor = UIColor.whiteColor;
	_volumeLabel.textAlignment = NSTextAlignmentRight;
	[_volumeView addSubview:_volumeLabel];
	_volumeProgressBackground = [[UIView alloc] initWithFrame:CGRectZero];
	_volumeProgressBackground.backgroundColor = SyzygyRGBColor(0x28, 0x2e, 0x38);
	[_volumeView addSubview:_volumeProgressBackground];
	_volumeProgressFill = [[UIView alloc] initWithFrame:CGRectZero];
	_volumeProgressFill.backgroundColor = UIColor.whiteColor;
	[_volumeProgressBackground addSubview:_volumeProgressFill];

	UITapGestureRecognizer *doubleTapGesture = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleDoubleTap:)];
	doubleTapGesture.numberOfTapsRequired = 2;
	doubleTapGesture.cancelsTouchesInView = NO;
	doubleTapGesture.delegate = self;
	[_pillView addGestureRecognizer:doubleTapGesture];

	UITapGestureRecognizer *tapGesture = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)];
	tapGesture.cancelsTouchesInView = NO;
	tapGesture.delegate = self;
	[_pillView addGestureRecognizer:tapGesture];
	[tapGesture requireGestureRecognizerToFail:doubleTapGesture];

	UISwipeGestureRecognizer *leftSwipeGesture = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(handleSwipe:)];
	leftSwipeGesture.direction = UISwipeGestureRecognizerDirectionLeft;
	leftSwipeGesture.cancelsTouchesInView = NO;
	leftSwipeGesture.delegate = self;
	[_pillView addGestureRecognizer:leftSwipeGesture];
	UISwipeGestureRecognizer *rightSwipeGesture = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(handleSwipe:)];
	rightSwipeGesture.direction = UISwipeGestureRecognizerDirectionRight;
	rightSwipeGesture.cancelsTouchesInView = NO;
	rightSwipeGesture.delegate = self;
	[_pillView addGestureRecognizer:rightSwipeGesture];

	UILongPressGestureRecognizer *longPressGesture = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleLongPress:)];
	longPressGesture.minimumPressDuration = 0.5;
	[_pillView addGestureRecognizer:longPressGesture];
	[tapGesture requireGestureRecognizerToFail:longPressGesture];

	[self setNeedsLayout];
	[self layoutIfNeeded];
	self.hidden = NO;

	return self;
}

- (UIButton *)mediaButtonWithSystemImageNamed:(NSString *)name pointSize:(CGFloat)pointSize tag:(NSInteger)tag {
	UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
	button.backgroundColor = UIColor.clearColor;
	button.tintColor = SyzygyRGBColor(0x79, 0xc0, 0xff);
	button.tag = tag;
	UIImageSymbolConfiguration *configuration = [UIImageSymbolConfiguration configurationWithPointSize:pointSize weight:UIImageSymbolWeightSemibold];
	[button setImage:[UIImage systemImageNamed:name withConfiguration:configuration] forState:UIControlStateNormal];
	[button addTarget:self action:@selector(sendMediaCommand:) forControlEvents:UIControlEventTouchUpInside];
	[self.playerView addSubview:button];
	return button;
}

- (void)dealloc {
	[_mediaTimer invalidate];
	[_collapseTimer invalidate];
	[_chargingTimer invalidate];
	[_volumeTimer invalidate];
}

- (CGFloat)heightForState:(SyzygyState)state {
	switch (state) {
		case SyzygyStateMediaPeek: return kMediaPeekHeight;
		case SyzygyStateMediaPlayer: return kMediaPlayerHeight;
		case SyzygyStateCharging: return kMediaPeekHeight;
		case SyzygyStateVolume: return kMediaPeekHeight;
		case SyzygyStateExpanded: return kExpandedHeight;
		case SyzygyStateCollapsed: return kCollapsedHeight;
	}
}

- (void)layoutSubviews {
	[super layoutSubviews];

	self.pillView.bounds = (CGRect){CGPointZero, CGSizeMake(kSyzygyIslandWidth, [self heightForState:self.state])};
	self.pillView.center = CGPointMake(CGRectGetMidX(self.bounds), 0.0);
	self.pillView.layer.cornerRadius = kCornerRadius;
	[self.watermarkLabel sizeToFit];
	self.watermarkLabel.center = CGPointMake(CGRectGetMidX(self.pillView.bounds), kCollapsedHeight / 2.0);

	self.peekView.frame = self.pillView.bounds;
	self.peekLabel.frame = CGRectMake(13.0, kNotchOccludedHeight, kSyzygyIslandWidth - 26.0, 15.0);
	self.peekProgressBackground.frame = CGRectMake(13.0, kMediaPeekHeight - 2.0, kSyzygyIslandWidth - 26.0, 2.0);

	self.playerView.frame = self.pillView.bounds;
	self.titleLabel.frame = CGRectMake(13.0, 34.0, 132.0, 13.0);
	self.artistLabel.frame = CGRectMake(13.0, 49.0, 132.0, 12.0);
	self.artworkImageView.frame = CGRectMake(152.0, 34.0, 44.0, 44.0);
	self.previousButton.frame = CGRectMake(23.0, 62.0, 32.0, 18.0);
	self.playPauseButton.frame = CGRectMake(61.5, 62.0, 32.0, 18.0);
	self.nextButton.frame = CGRectMake(99.0, 62.0, 32.0, 18.0);
	self.elapsedLabel.frame = CGRectMake(13.0, 81.0, 32.0, 11.0);
	self.durationLabel.frame = CGRectMake(164.0, 81.0, 32.0, 11.0);
	self.playerProgressBackground.frame = CGRectMake(50.0, 85.5, 109.0, 2.0);
	self.chargingView.frame = self.pillView.bounds;
	[self.chargingLabel sizeToFit];
	CGFloat chargingLabelWidth = self.chargingLabel.bounds.size.width;
	CGFloat chargingContentWidth = 15.0 + 4.0 + chargingLabelWidth;
	CGFloat chargingContentX = floor((kSyzygyIslandWidth - chargingContentWidth) / 2.0);
	self.chargingBoltImageView.frame = CGRectMake(chargingContentX, 32.0, 15.0, 14.0);
	self.chargingLabel.frame = CGRectMake(chargingContentX + 19.0, 31.0, chargingLabelWidth, 16.0);
	self.volumeView.frame = self.pillView.bounds;
	self.volumeImageView.frame = CGRectMake(13.0, 32.0, 15.0, 14.0);
	self.volumeLabel.frame = CGRectMake(155.0, 31.0, 41.0, 16.0);
	self.volumeProgressBackground.frame = CGRectMake(35.0, 38.0, 114.0, 3.0);
	[self updateMediaTime];
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
	if (self.hidden || !self.userInteractionEnabled || self.alpha <= 0.0 || self.pillView.hidden) {
		return nil;
	}

	CGPoint pillPoint = [self.pillView convertPoint:point fromView:self];
	if ([self.pillView pointInside:pillPoint withEvent:event]) {
		return [super hitTest:point withEvent:event];
	}

	return nil;
}

- (void)setState:(SyzygyState)state animated:(BOOL)animated {
	_state = state;
	self.peekView.hidden = state != SyzygyStateMediaPeek;
	self.playerView.hidden = state != SyzygyStateMediaPlayer;
	self.chargingView.hidden = state != SyzygyStateCharging;
	self.volumeView.hidden = state != SyzygyStateVolume;

	if (state == SyzygyStateMediaPeek || state == SyzygyStateMediaPlayer) {
		[self startMediaTimer];
	} else {
		[self.mediaTimer invalidate];
		self.mediaTimer = nil;
	}

	void (^animations)(void) = ^{
		[self setNeedsLayout];
		[self layoutIfNeeded];
	};
	if (animated) {
		[UIView animateWithDuration:0.55 delay:0.0 usingSpringWithDamping:0.72 initialSpringVelocity:0.6 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:animations completion:nil];
	} else {
		animations();
	}

	NSArray<NSString *> *stateNames = @[@"collapsed", @"media-peek", @"media-player", @"expanded", @"charging", @"volume"];
	SyzygyMediaEventLog([NSString stringWithFormat:@"[Syzygy] state=%@", stateNames[state]]);
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
	if ([touch.view isKindOfClass:UIControl.class]) return NO;
	if (self.state == SyzygyStateMediaPlayer && [touch.view isDescendantOfView:self.artworkImageView]) return NO;
	return YES;
}

- (void)handleDoubleTap:(UITapGestureRecognizer *)gesture {
	if (gesture.state != UIGestureRecognizerStateEnded) return;
	if (self.state == SyzygyStateMediaPeek || self.state == SyzygyStateMediaPlayer) {
		[self performMediaCommand:MRMediaRemoteCommandTogglePlayPause];
	}
}

- (void)handleSwipe:(UISwipeGestureRecognizer *)gesture {
	if (gesture.state != UIGestureRecognizerStateEnded) return;
	if (self.state != SyzygyStateMediaPeek && self.state != SyzygyStateMediaPlayer) return;
	MRMediaRemoteCommand command = gesture.direction == UISwipeGestureRecognizerDirectionLeft ? MRMediaRemoteCommandNextTrack : MRMediaRemoteCommandPreviousTrack;
	[self performMediaCommand:command];
}

- (void)handleArtworkTap:(UITapGestureRecognizer *)gesture {
	if (gesture.state != UIGestureRecognizerStateEnded || !self.sourceBundleIdentifier.length) return;
	Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
	id workspace = [workspaceClass respondsToSelector:@selector(defaultWorkspace)] ? [workspaceClass defaultWorkspace] : nil;
	BOOL opened = [workspace openApplicationWithBundleID:self.sourceBundleIdentifier];
	SyzygyMediaEventLog([NSString stringWithFormat:@"[Syzygy] open source=%@ opened=%d", self.sourceBundleIdentifier, opened]);
}

- (void)handleTap:(UITapGestureRecognizer *)gesture {
	if (gesture.state != UIGestureRecognizerStateEnded) {
		return;
	}
	if (self.state == SyzygyStateMediaPlayer || self.state == SyzygyStateExpanded) {
		return;
	}

	if (self.isPlaying) {
		self.manuallyDismissed = NO;
		[self.collapseTimer invalidate];
		self.collapseTimer = nil;
		[self setState:SyzygyStateMediaPlayer animated:YES];
	}
}

- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture {
	if (gesture.state != UIGestureRecognizerStateBegan) {
		return;
	}

	UIImpactFeedbackGenerator *feedbackGenerator = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
	[feedbackGenerator prepare];
	[feedbackGenerator impactOccurred];
	[self.pillView.layer removeAnimationForKey:@"SyzygyHeartbeat"];

	CABasicAnimation *heartbeat = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
	heartbeat.fromValue = @1.0;
	heartbeat.toValue = @1.12;
	heartbeat.duration = 0.18;
	heartbeat.autoreverses = YES;
	heartbeat.repeatCount = 2.0;
	heartbeat.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
	[self.pillView.layer addAnimation:heartbeat forKey:@"SyzygyHeartbeat"];
}

- (void)startMediaTimer {
	if (self.mediaTimer) {
		return;
	}
	__weak typeof(self) weakSelf = self;
	self.mediaTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *timer) {
		[weakSelf updateMediaTime];
	}];
}

- (NSTimeInterval)currentElapsed {
	NSTimeInterval elapsed = self.baseElapsed;
	if (self.isPlaying) {
		elapsed += MAX(0.0, -[self.infoDate timeIntervalSinceNow]);
	}
	if (self.duration > 0.0) {
		elapsed = MIN(self.duration, elapsed);
	}
	return MAX(0.0, elapsed);
}

- (void)updateMediaTime {
	NSTimeInterval elapsed = [self currentElapsed];
	NSTimeInterval remaining = MAX(0.0, self.duration - elapsed);
	NSString *artist = self.artist.length ? self.artist : @"Unknown Artist";
	NSString *title = self.trackTitle.length ? self.trackTitle : @"Unknown Title";
	self.peekLabel.text = [NSString stringWithFormat:@"%@ — %@ · %@", artist, title, SyzygyTimeString(remaining)];
	self.titleLabel.text = title;
	self.artistLabel.text = artist;
	self.elapsedLabel.text = SyzygyTimeString(elapsed);
	self.durationLabel.text = SyzygyTimeString(self.duration);

	CGFloat progress = self.duration > 0.0 ? MIN(1.0, MAX(0.0, elapsed / self.duration)) : 0.0;
	self.peekProgressFill.frame = CGRectMake(0.0, 0.0, self.peekProgressBackground.bounds.size.width * progress, 2.0);
	self.playerProgressFill.frame = CGRectMake(0.0, 0.0, self.playerProgressBackground.bounds.size.width * progress, 2.0);

	NSString *playPauseImage = self.isPlaying ? @"pause.fill" : @"play.fill";
	UIImageSymbolConfiguration *configuration = [UIImageSymbolConfiguration configurationWithPointSize:18.0 weight:UIImageSymbolWeightSemibold];
	[self.playPauseButton setImage:[UIImage systemImageNamed:playPauseImage withConfiguration:configuration] forState:UIControlStateNormal];
}

- (void)updateNowPlayingInfo:(NSDictionary *)info playing:(BOOL)playing {
	BOOL wasPlaying = self.isPlaying;
	NSString *artist = [info[(__bridge NSString *)kMRMediaRemoteNowPlayingInfoArtist] description];
	NSString *title = [info[(__bridge NSString *)kMRMediaRemoteNowPlayingInfoTitle] description];
	NSNumber *duration = info[(__bridge NSString *)kMRMediaRemoteNowPlayingInfoDuration];
	NSNumber *elapsed = info[(__bridge NSString *)kMRMediaRemoteNowPlayingInfoElapsedTime];
	NSString *uniqueIdentifier = [info[(__bridge NSString *)kMRMediaRemoteNowPlayingInfoUniqueIdentifier] description];
	NSString *trackIdentifier = uniqueIdentifier.length ? uniqueIdentifier : [NSString stringWithFormat:@"%@|%@|%.3f", artist ?: @"", title ?: @"", duration.doubleValue];
	NSString *sourceBundleIdentifier = [info[@"kMRMediaRemoteNowPlayingInfoClientBundleIdentifier"] description];
	if (!info.count) {
		trackIdentifier = nil;
		sourceBundleIdentifier = nil;
	}
	BOOL trackChanged = !((self.trackIdentifier == trackIdentifier) || [self.trackIdentifier isEqualToString:trackIdentifier]);

	self.playing = playing;
	self.artist = artist;
	self.trackTitle = title;
	self.trackIdentifier = trackIdentifier;
	self.sourceBundleIdentifier = sourceBundleIdentifier;
	self.duration = MAX(0.0, duration.doubleValue);
	self.baseElapsed = MAX(0.0, elapsed.doubleValue);
	self.infoDate = [NSDate date];

	NSData *artworkData = info[(__bridge NSString *)kMRMediaRemoteNowPlayingInfoArtworkData];
	self.artworkImageView.image = artworkData.length ? [UIImage imageWithData:artworkData] : nil;

	if (trackChanged || wasPlaying != playing) {
		self.manuallyDismissed = NO;
	}

	SyzygyMediaEventLog([NSString stringWithFormat:@"[Syzygy] nowPlaying playing=%d artist=%@ title=%@ duration=%.1f elapsed=%.1f trackChanged=%d", playing, artist, title, self.duration, self.baseElapsed, trackChanged]);

	if (playing) {
		[self.collapseTimer invalidate];
		self.collapseTimer = nil;
		if (self.state != SyzygyStateMediaPlayer && self.state != SyzygyStateCharging && self.state != SyzygyStateVolume && !self.manuallyDismissed) {
			[self setState:SyzygyStateMediaPeek animated:YES];
		}
	} else if (self.state == SyzygyStateMediaPeek || self.state == SyzygyStateMediaPlayer) {
		[self scheduleCollapseAfter:4.0];
	}
	[self updateMediaTime];
}

- (void)showChargingAnimation {
	if (self.state == SyzygyStateCharging || self.state == SyzygyStateVolume) return;
	[self.chargingTimer invalidate];
	self.chargingReturnState = self.state;
	float batteryLevel = UIDevice.currentDevice.batteryLevel;
	self.chargingLabel.text = batteryLevel >= 0.0 ? [NSString stringWithFormat:@"%ld%%", (long)round(batteryLevel * 100.0)] : @"--%";
	[self setState:SyzygyStateCharging animated:YES];
	self.chargingBoltImageView.transform = CGAffineTransformMakeScale(0.65, 0.65);
	self.chargingBoltImageView.alpha = 0.25;
	[UIView animateWithDuration:0.28 delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^{
		self.chargingBoltImageView.transform = CGAffineTransformIdentity;
		self.chargingBoltImageView.alpha = 1.0;
	} completion:nil];
	__weak typeof(self) weakSelf = self;
	self.chargingTimer = [NSTimer scheduledTimerWithTimeInterval:2.5 repeats:NO block:^(NSTimer *timer) {
		weakSelf.chargingTimer = nil;
		SyzygyState returnState = weakSelf.chargingReturnState;
		if (weakSelf.isPlaying && returnState != SyzygyStateMediaPlayer && returnState != SyzygyStateMediaPeek) returnState = SyzygyStateMediaPeek;
		if (!weakSelf.isPlaying && (returnState == SyzygyStateMediaPlayer || returnState == SyzygyStateMediaPeek)) returnState = SyzygyStateCollapsed;
		[weakSelf setState:returnState animated:YES];
	}];
	SyzygyMediaEventLog([NSString stringWithFormat:@"[Syzygy] charging animation level=%@", self.chargingLabel.text]);
}

- (void)showVolume:(float)volume {
	volume = MIN(1.0, MAX(0.0, volume));
	if (self.state == SyzygyStateCharging) {
		[self.chargingTimer invalidate];
		self.chargingTimer = nil;
		self.volumeReturnState = self.chargingReturnState;
	} else if (self.state != SyzygyStateVolume) {
		self.volumeReturnState = self.state;
	}
	NSString *symbol = volume <= 0.001 ? @"speaker.slash.fill" : (volume < 0.5 ? @"speaker.wave.1.fill" : @"speaker.wave.2.fill");
	UIImageSymbolConfiguration *configuration = [UIImageSymbolConfiguration configurationWithPointSize:13.0 weight:UIImageSymbolWeightSemibold];
	self.volumeImageView.image = [UIImage systemImageNamed:symbol withConfiguration:configuration];
	self.volumeLabel.text = [NSString stringWithFormat:@"%ld%%", (long)round(volume * 100.0)];
	[self setState:SyzygyStateVolume animated:self.state != SyzygyStateVolume];
	[UIView animateWithDuration:0.15 animations:^{
		self.volumeProgressFill.frame = CGRectMake(0.0, 0.0, self.volumeProgressBackground.bounds.size.width * volume, 3.0);
	}];
	[self.volumeTimer invalidate];
	__weak typeof(self) weakSelf = self;
	self.volumeTimer = [NSTimer scheduledTimerWithTimeInterval:1.5 repeats:NO block:^(NSTimer *timer) {
		weakSelf.volumeTimer = nil;
		SyzygyState returnState = weakSelf.volumeReturnState;
		if (weakSelf.isPlaying && returnState != SyzygyStateMediaPlayer && returnState != SyzygyStateMediaPeek) returnState = SyzygyStateMediaPeek;
		if (!weakSelf.isPlaying && (returnState == SyzygyStateMediaPlayer || returnState == SyzygyStateMediaPeek)) returnState = SyzygyStateCollapsed;
		[weakSelf setState:returnState animated:YES];
	}];
}

- (void)scheduleCollapseAfter:(NSTimeInterval)delay {
	[self.collapseTimer invalidate];
	__weak typeof(self) weakSelf = self;
	self.collapseTimer = [NSTimer scheduledTimerWithTimeInterval:delay repeats:NO block:^(NSTimer *timer) {
		[weakSelf collapseAfterTimeout];
	}];
}

- (void)collapseAfterTimeout {
	self.collapseTimer = nil;
	if (self.state == SyzygyStateExpanded || (!self.isPlaying && (self.state == SyzygyStateMediaPeek || self.state == SyzygyStateMediaPlayer))) {
		[self setState:SyzygyStateCollapsed animated:YES];
	}
}

- (void)dismissManually {
	if (self.state == SyzygyStateCollapsed) {
		return;
	}
	if (self.isPlaying) {
		self.manuallyDismissed = YES;
	}
	[self.collapseTimer invalidate];
	self.collapseTimer = nil;
	[self setState:SyzygyStateCollapsed animated:YES];
}

- (void)sendMediaCommand:(UIButton *)button {
	[self performMediaCommand:(MRMediaRemoteCommand)button.tag];
}

- (void)performMediaCommand:(MRMediaRemoteCommand)command {
	Boolean sent = MRMediaRemoteSendCommand(command, nil);
	if (sent) {
		UIImpactFeedbackGenerator *feedbackGenerator = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
		[feedbackGenerator prepare];
		[feedbackGenerator impactOccurred];
	}
	SyzygyMediaEventLog([NSString stringWithFormat:@"[Syzygy] media command=%ld sent=%d", (long)command, sent]);
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
		SyzygyRefreshNowPlaying();
	});
}

- (void)invalidate {
	[self.mediaTimer invalidate];
	self.mediaTimer = nil;
	[self.collapseTimer invalidate];
	self.collapseTimer = nil;
	[self.chargingTimer invalidate];
	self.chargingTimer = nil;
	[self.volumeTimer invalidate];
	self.volumeTimer = nil;
	[self.pillView.layer removeAllAnimations];
	self.hidden = YES;
}

@end

static SyzygyOverlayWindow *gSyzygyOverlayWindow;
static NSUInteger gSyzygyMediaRequestGeneration;

void SyzygyRefreshNowPlaying(void) {
	NSUInteger generation = ++gSyzygyMediaRequestGeneration;
	dispatch_group_t group = dispatch_group_create();
	__block NSDictionary *nowPlayingInfo = nil;
	__block BOOL playing = NO;

	dispatch_group_enter(group);
	MRMediaRemoteGetNowPlayingInfo(dispatch_get_main_queue(), ^(CFDictionaryRef information) {
		if (information) {
			nowPlayingInfo = [(__bridge NSDictionary *)information copy];
		}
		dispatch_group_leave(group);
	});

	dispatch_group_enter(group);
	MRMediaRemoteGetNowPlayingApplicationIsPlaying(dispatch_get_main_queue(), ^(Boolean isPlaying) {
		playing = isPlaying;
		dispatch_group_leave(group);
	});

	dispatch_group_notify(group, dispatch_get_main_queue(), ^{
		if (generation == gSyzygyMediaRequestGeneration) {
			[gSyzygyOverlayWindow updateNowPlayingInfo:nowPlayingInfo ?: @{} playing:playing];
		}
	});
}

static void SyzygyNowPlayingNotification(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
	SyzygyMediaEventLog([NSString stringWithFormat:@"[Syzygy] nowPlaying notification=%@", name]);
	SyzygyRefreshNowPlaying();
}

static BOOL SyzygyBooleanPreference(CFStringRef key, BOOL defaultValue) {
	CFPropertyListRef value = CFPreferencesCopyAppValue(key, kSyzygyPreferencesDomain);
	if (!value) {
		return defaultValue;
	}

	BOOL result = defaultValue;
	if (CFGetTypeID(value) == CFBooleanGetTypeID()) {
		result = CFBooleanGetValue((CFBooleanRef)value);
	}
	CFRelease(value);
	return result;
}

static void SyzygyReloadPreferences(void) {
	CFPreferencesAppSynchronize(kSyzygyPreferencesDomain);
	gSyzygyEnabled = SyzygyBooleanPreference(CFSTR("Enabled"), YES);
	[gSyzygyOverlayWindow setNeedsLayout];
	[gSyzygyOverlayWindow layoutIfNeeded];
}

static void SyzygyUpdateOverlay(void) {
	if (!gSyzygyEnabled) {
		[gSyzygyOverlayWindow invalidate];
		gSyzygyOverlayWindow = nil;
		return;
	}

	if (gSyzygyOverlayWindow) {
		return;
	}

	gSyzygyOverlayWindow = [[SyzygyOverlayWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
	if (@available(iOS 13.0, *)) {
		UIWindowScene *fallbackScene = nil;
		for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
			if (![scene isKindOfClass:UIWindowScene.class] || scene.activationState == UISceneActivationStateUnattached) {
				continue;
			}
			UIWindowScene *windowScene = (UIWindowScene *)scene;
			fallbackScene = fallbackScene ?: windowScene;
			if (scene.activationState == UISceneActivationStateForegroundActive) {
				fallbackScene = windowScene;
				break;
			}
		}
		gSyzygyOverlayWindow.windowScene = fallbackScene;
	}
	NSLog(@"[Syzygy] installed version 0.3.0-beta");
	SyzygyRefreshNowPlaying();
}

static BOOL gSyzygyPowerConnected;

@interface SyzygyRuntime : NSObject
+ (void)bootstrap;
@end

@implementation SyzygyRuntime

+ (void)bootstrap {
	static dispatch_once_t onceToken;
	dispatch_once(&onceToken, ^{
		[NSNotificationCenter.defaultCenter addObserver:self selector:@selector(syzygy_launched:) name:UIApplicationDidFinishLaunchingNotification object:nil];
	});
}

+ (void)syzygy_launched:(NSNotification *)notification {
	SyzygyReloadPreferences();
	SyzygyUpdateOverlay();

	static dispatch_once_t batteryOnceToken;
	dispatch_once(&batteryOnceToken, ^{
		UIDevice.currentDevice.batteryMonitoringEnabled = YES;
		UIDeviceBatteryState batteryState = UIDevice.currentDevice.batteryState;
		gSyzygyPowerConnected = batteryState == UIDeviceBatteryStateCharging || batteryState == UIDeviceBatteryStateFull;
		[NSNotificationCenter.defaultCenter addObserver:self selector:@selector(syzygy_batteryStateChanged:) name:UIDeviceBatteryStateDidChangeNotification object:nil];
	});

	static dispatch_once_t mediaOnceToken;
	dispatch_once(&mediaOnceToken, ^{
		MRMediaRemoteRegisterForNowPlayingNotifications(dispatch_get_main_queue());
		CFNotificationCenterRef center = CFNotificationCenterGetLocalCenter();
		CFNotificationCenterAddObserver(center, NULL, SyzygyNowPlayingNotification, kMRMediaRemoteNowPlayingInfoDidChangeNotification, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
		CFNotificationCenterAddObserver(center, NULL, SyzygyNowPlayingNotification, kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
		CFNotificationCenterAddObserver(center, NULL, SyzygyNowPlayingNotification, kMRMediaRemoteNowPlayingApplicationDidChangeNotification, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
	});
	SyzygyRefreshNowPlaying();
}

+ (void)syzygy_batteryStateChanged:(NSNotification *)notification {
	UIDeviceBatteryState batteryState = UIDevice.currentDevice.batteryState;
	BOOL powerConnected = batteryState == UIDeviceBatteryStateCharging || batteryState == UIDeviceBatteryStateFull;
	BOOL justConnected = powerConnected && !gSyzygyPowerConnected;
	gSyzygyPowerConnected = powerConnected;
	if (justConnected) [gSyzygyOverlayWindow showChargingAnimation];
}

@end

static void SyzygyUpdateVolumeFromSystem(void) {
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
		float volume = -1.0;
		Class volumeControlClass = NSClassFromString(@"VolumeControl");
		id volumeControl = [volumeControlClass respondsToSelector:@selector(sharedVolumeControl)] ? [volumeControlClass sharedVolumeControl] : nil;
		if ([volumeControl respondsToSelector:@selector(getMediaVolume)]) volume = [volumeControl getMediaVolume];
		if (volume < 0.0) {
			Class controllerClass = NSClassFromString(@"AVSystemController");
			id controller = [controllerClass respondsToSelector:@selector(sharedAVSystemController)] ? [controllerClass sharedAVSystemController] : nil;
			[controller getVolume:&volume forCategory:@"Audio/Video"];
		}
		SyzygyMediaEventLog([NSString stringWithFormat:@"[Syzygy] hardware volume=%.3f", volume]);
		if (volume >= 0.0) [gSyzygyOverlayWindow showVolume:volume];
	});
}

%hook SBVolumeControl
- (void)increaseVolume {
	%orig;
	SyzygyUpdateVolumeFromSystem();
}

- (void)decreaseVolume {
	%orig;
	SyzygyUpdateVolumeFromSystem();
}
%end

static __unsafe_unretained UITouch *gSyzygyTrackedTouch;
static CGPoint gSyzygyTouchStartPoint;
static BOOL gSyzygyTouchMoved;

%hook UIWindow

- (void)sendEvent:(UIEvent *)event {
	if (!gSyzygyOverlayWindow || gSyzygyOverlayWindow.state == SyzygyStateCollapsed) {
		%orig;
		return;
	}

	%orig;

	NSSet *touches = event.allTouches;
	if (touches.count != 1) {
		if (touches.count > 1) {
			gSyzygyTrackedTouch = nil;
		}
		return;
	}

	UITouch *touch = touches.anyObject;
	CGPoint point = [touch locationInView:gSyzygyOverlayWindow];
	if (touch.phase == UITouchPhaseBegan) {
		gSyzygyTrackedTouch = touch;
		gSyzygyTouchStartPoint = point;
		gSyzygyTouchMoved = NO;
		return;
	}

	if (touch != gSyzygyTrackedTouch) {
		return;
	}

	CGFloat dx = point.x - gSyzygyTouchStartPoint.x;
	CGFloat dy = point.y - gSyzygyTouchStartPoint.y;
	if (dx * dx + dy * dy > 100.0) {
		gSyzygyTouchMoved = YES;
	}

	if (touch.phase == UITouchPhaseCancelled) {
		gSyzygyTrackedTouch = nil;
		return;
	}
	if (touch.phase != UITouchPhaseEnded) {
		return;
	}

	BOOL isSingleTap = touch.tapCount == 1 && !gSyzygyTouchMoved;
	gSyzygyTrackedTouch = nil;
	if (!isSingleTap) {
		return;
	}

	CGRect pillFrame = [gSyzygyOverlayWindow.pillView convertRect:gSyzygyOverlayWindow.pillView.bounds toView:gSyzygyOverlayWindow];
	if (!CGRectContainsPoint(CGRectInset(pillFrame, -8.0, -8.0), point)) {
		if (gSyzygyOverlayWindow.state == SyzygyStateMediaPlayer) {
			[gSyzygyOverlayWindow setState:SyzygyStateMediaPeek animated:YES];
		} else if (gSyzygyOverlayWindow.state == SyzygyStateExpanded && !gSyzygyOverlayWindow.isPlaying) {
			[gSyzygyOverlayWindow dismissManually];
		}
	}
}

%end

%ctor {
	@autoreleasepool {
		[SyzygyRuntime bootstrap];
		static int reloadNotificationToken;
		notify_register_dispatch(kSyzygyReloadNotification, &reloadNotificationToken, dispatch_get_main_queue(), ^(int token) {
			SyzygyReloadPreferences();
			SyzygyUpdateOverlay();
		});
	}
}
