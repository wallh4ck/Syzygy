#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <notify.h>

static CFStringRef const kSyzygyPreferencesDomain = CFSTR("com.astro.syzygy");
static char const *kSyzygyReloadNotification = "com.astro.syzygy/ReloadPrefs";

static BOOL gSyzygyEnabled = YES;
static CGFloat const kSyzygyIslandWidth = 209.0;
static CGFloat gSyzygyCollapsedHeight = 30.0;
static CGFloat gSyzygyExpandedHeight = 70.0;
static CGFloat gSyzygyCornerRadius = 22.0;
static NSDate *gSyzygyInstallDate;

@interface SyzygyOverlayWindow : UIWindow
@property (nonatomic, strong) UIView *pillView;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UILabel *watermarkLabel;
@property (nonatomic, strong) NSTimer *uptimeTimer;
@property (nonatomic, strong) NSTimer *collapseTimer;
@property (nonatomic, assign, getter=isExpanded) BOOL expanded;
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

	UIViewController *rootViewController = [[UIViewController alloc] init];
	self.rootViewController = rootViewController;
	UIView *contentView = rootViewController.view;
	contentView.backgroundColor = UIColor.clearColor;
	contentView.opaque = NO;

	_pillView = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, kSyzygyIslandWidth, gSyzygyCollapsedHeight)];
	_pillView.backgroundColor = UIColor.blackColor;
	_pillView.clipsToBounds = YES;
	_pillView.layer.anchorPoint = CGPointMake(0.5, 0.0);
	_pillView.layer.cornerRadius = gSyzygyCornerRadius;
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

	_statusLabel = [[UILabel alloc] initWithFrame:CGRectZero];
	_statusLabel.font = [UIFont monospacedSystemFontOfSize:11.0 weight:UIFontWeightRegular];
	_statusLabel.textColor = [UIColor colorWithRed:0x79 / 255.0 green:0xc0 / 255.0 blue:0xff / 255.0 alpha:1.0];
	_statusLabel.textAlignment = NSTextAlignmentCenter;
	_statusLabel.alpha = 0.0;
	_statusLabel.hidden = YES;
	[_pillView addSubview:_statusLabel];

	UITapGestureRecognizer *tapGesture = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)];
	[_pillView addGestureRecognizer:tapGesture];

	UILongPressGestureRecognizer *longPressGesture = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleLongPress:)];
	longPressGesture.minimumPressDuration = 0.5;
	[_pillView addGestureRecognizer:longPressGesture];
	[tapGesture requireGestureRecognizerToFail:longPressGesture];

	[self setNeedsLayout];
	[self layoutIfNeeded];
	self.hidden = NO;

	return self;
}

- (void)dealloc {
	[_uptimeTimer invalidate];
	[_collapseTimer invalidate];
}

- (void)layoutSubviews {
	[super layoutSubviews];

	CGSize pillSize = CGSizeMake(kSyzygyIslandWidth, self.isExpanded ? gSyzygyExpandedHeight : gSyzygyCollapsedHeight);
	self.pillView.bounds = (CGRect){CGPointZero, pillSize};
	self.pillView.center = CGPointMake(CGRectGetMidX(self.bounds), 0.0);
	self.pillView.layer.cornerRadius = gSyzygyCornerRadius;
	[self.watermarkLabel sizeToFit];
	self.watermarkLabel.center = CGPointMake(CGRectGetMidX(self.pillView.bounds), gSyzygyCollapsedHeight / 2.0);
	self.statusLabel.frame = CGRectInset(self.pillView.bounds, 10.0, 0.0);
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
	if (self.hidden || !self.userInteractionEnabled || self.alpha <= 0.0 || self.pillView.hidden) {
		return nil;
	}

	CGPoint pillPoint = [self.pillView convertPoint:point fromView:self];
	if ([self.pillView pointInside:pillPoint withEvent:event]) {
		return self.pillView;
	}

	return nil;
}

- (void)handleTap:(UITapGestureRecognizer *)gesture {
	if (gesture.state != UIGestureRecognizerStateEnded) {
		return;
	}

	self.expanded = !self.isExpanded;
	[self updateExpandedState];
	if (self.isExpanded) {
		[self startCollapseTimer];
	}
}

- (void)updateExpandedState {
	[self.collapseTimer invalidate];
	self.collapseTimer = nil;

	if (self.isExpanded) {
		self.statusLabel.hidden = NO;
		[self updateUptime];
		[self startUptimeTimer];
	} else {
		[self.uptimeTimer invalidate];
		self.uptimeTimer = nil;
	}

	[UIView animateWithDuration:0.55
						  delay:0.0
		 usingSpringWithDamping:0.72
		  initialSpringVelocity:0.6
						options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
					 animations:^{
		[self setNeedsLayout];
		[self layoutIfNeeded];
		self.statusLabel.alpha = self.isExpanded ? 1.0 : 0.0;
	}
					 completion:^(BOOL finished) {
		if (!self.isExpanded) {
			self.statusLabel.hidden = YES;
		}
	}];
}

- (void)startCollapseTimer {
	[self.collapseTimer invalidate];
	__weak typeof(self) weakSelf = self;
	self.collapseTimer = [NSTimer scheduledTimerWithTimeInterval:12.0 repeats:NO block:^(NSTimer *timer) {
		[weakSelf collapseAfterTimeout];
	}];
}

- (void)collapseAfterTimeout {
	self.collapseTimer = nil;
	if (!self.isExpanded) {
		return;
	}
	self.expanded = NO;
	[self updateExpandedState];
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

- (void)startUptimeTimer {
	[self.uptimeTimer invalidate];
	__weak typeof(self) weakSelf = self;
	self.uptimeTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *timer) {
		[weakSelf updateUptime];
	}];
}

- (void)updateUptime {
	NSTimeInterval uptime = MAX(0.0, -[gSyzygyInstallDate timeIntervalSinceNow]);
	self.statusLabel.text = [NSString stringWithFormat:@"Syzygy 0.1.9 · island alive %llus", (unsigned long long)uptime];
}

- (void)invalidate {
	[self.uptimeTimer invalidate];
	self.uptimeTimer = nil;
	[self.collapseTimer invalidate];
	self.collapseTimer = nil;
	[self.pillView.layer removeAllAnimations];
	self.hidden = YES;
}

@end

static SyzygyOverlayWindow *gSyzygyOverlayWindow;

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

static CGFloat SyzygyCGFloatPreference(CFStringRef key, CGFloat defaultValue, CGFloat minimum, CGFloat maximum) {
	CFPropertyListRef value = CFPreferencesCopyAppValue(key, kSyzygyPreferencesDomain);
	if (!value) {
		return defaultValue;
	}

	double result = defaultValue;
	if (CFGetTypeID(value) == CFNumberGetTypeID()) {
		CFNumberGetValue((CFNumberRef)value, kCFNumberDoubleType, &result);
	}
	CFRelease(value);
	return MIN(maximum, MAX(minimum, result));
}

static void SyzygyReloadPreferences(void) {
	CFPreferencesAppSynchronize(kSyzygyPreferencesDomain);
	gSyzygyEnabled = SyzygyBooleanPreference(CFSTR("Enabled"), YES);
	gSyzygyCollapsedHeight = SyzygyCGFloatPreference(CFSTR("CollapsedHeight"), 30.0, 0.0, 80.0);
	gSyzygyExpandedHeight = SyzygyCGFloatPreference(CFSTR("ExpandedHeight"), 70.0, 60.0, 220.0);
	gSyzygyCornerRadius = SyzygyCGFloatPreference(CFSTR("CornerRadius"), 22.0, 0.0, 30.0);
	[gSyzygyOverlayWindow setNeedsLayout];
	[gSyzygyOverlayWindow layoutIfNeeded];
}

static void SyzygyUpdateOverlay(void) {
	if (!gSyzygyEnabled) {
		[gSyzygyOverlayWindow invalidate];
		gSyzygyOverlayWindow = nil;
		gSyzygyInstallDate = nil;
		return;
	}

	if (gSyzygyOverlayWindow) {
		return;
	}

	gSyzygyInstallDate = [NSDate date];
	gSyzygyOverlayWindow = [[SyzygyOverlayWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
	if (@available(iOS 13.0, *)) {
		UIWindowScene *fallbackScene = nil;
		for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
			if (![scene isKindOfClass:UIWindowScene.class] ||
				scene.activationState == UISceneActivationStateUnattached) {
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
	NSLog(@"[Syzygy] installed version 0.1.9");
}

@interface SyzygyRuntime : NSObject
+ (void)bootstrap;
@end

@implementation SyzygyRuntime

+ (void)bootstrap {
	static dispatch_once_t onceToken;
	dispatch_once(&onceToken, ^{
		[NSNotificationCenter.defaultCenter addObserver:self
						   selector:@selector(syzygy_launched:)
							   name:UIApplicationDidFinishLaunchingNotification
							 object:nil];
	});
}

+ (void)syzygy_launched:(NSNotification *)notification {
	SyzygyReloadPreferences();
	SyzygyUpdateOverlay();
}

@end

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
