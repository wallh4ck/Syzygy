#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <notify.h>

static CFStringRef const kSyzygyPreferencesDomain = CFSTR("com.astro.syzygy");
static char const *kSyzygyReloadNotification = "com.astro.syzygy/ReloadPrefs";

static BOOL gSyzygyEnabled = YES;
static BOOL gSyzygyDebugOutline = YES;
static CGFloat gSyzygyNotchBottom = 26.0;
static CGFloat gSyzygyIslandWidth = 232.0;
static CGFloat gSyzygyIslandHeight = 78.0;
static NSDate *gSyzygyInstallDate;

@interface SyzygyOverlayWindow : UIWindow <CAAnimationDelegate>
@property (nonatomic, strong) UIView *pillView;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) CAShapeLayer *debugOutline;
@property (nonatomic, strong) NSTimer *uptimeTimer;
@property (nonatomic, assign, getter=isExpanded) BOOL expanded;
- (void)applyPreferences;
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

	_pillView = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 170.0, 6.0)];
	_pillView.backgroundColor = UIColor.blackColor;
	_pillView.clipsToBounds = YES;
	_pillView.layer.anchorPoint = CGPointMake(0.5, 0.0);
	_pillView.layer.cornerRadius = 14.0;
	_pillView.layer.maskedCorners = kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
	[contentView addSubview:_pillView];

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

	_debugOutline = [CAShapeLayer layer];
	_debugOutline.fillColor = UIColor.clearColor.CGColor;
	_debugOutline.strokeColor = [UIColor colorWithRed:0x79 / 255.0 green:0xc0 / 255.0 blue:0xff / 255.0 alpha:1.0].CGColor;
	_debugOutline.lineWidth = 1.0;
	_debugOutline.lineDashPattern = @[@6, @4];
	[contentView.layer addSublayer:_debugOutline];

	[self applyPreferences];
	[self startBreathing];
	[self setNeedsLayout];
	[self layoutIfNeeded];
	self.hidden = NO;

	return self;
}

- (void)dealloc {
	[_uptimeTimer invalidate];
}

- (void)layoutSubviews {
	[super layoutSubviews];

	CGSize pillSize = self.isExpanded ? CGSizeMake(gSyzygyIslandWidth, gSyzygyIslandHeight) : CGSizeMake(170.0, 6.0);
	self.pillView.bounds = (CGRect){CGPointZero, pillSize};
	self.pillView.center = CGPointMake(CGRectGetMidX(self.bounds), gSyzygyNotchBottom - 8.0);
	self.pillView.layer.cornerRadius = 14.0;
	self.statusLabel.frame = CGRectInset(self.pillView.bounds, 10.0, 0.0);

	UIView *contentView = self.rootViewController.view;
	self.debugOutline.frame = contentView.bounds;
	CGRect safeAreaRect = UIEdgeInsetsInsetRect(contentView.bounds, self.safeAreaInsets);
	self.debugOutline.path = [UIBezierPath bezierPathWithRect:safeAreaRect].CGPath;
}

- (void)safeAreaInsetsDidChange {
	[super safeAreaInsetsDidChange];
	[self setNeedsLayout];
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
	if (self.hidden || !self.userInteractionEnabled || self.alpha <= 0.0 || self.pillView.hidden) {
		return nil;
	}

	CGPoint pillPoint = [self.pillView convertPoint:point fromView:self];
	return [self.pillView pointInside:pillPoint withEvent:event] ? self.pillView : nil;
}

- (void)applyPreferences {
	self.debugOutline.hidden = !gSyzygyDebugOutline;
	[self setNeedsLayout];
}

- (void)startBreathing {
	if ([self.pillView.layer animationForKey:@"SyzygyBreathing"] || [self.pillView.layer animationForKey:@"SyzygyHeartbeat"]) {
		return;
	}

	CABasicAnimation *breathing = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
	breathing.fromValue = @1.0;
	breathing.toValue = @1.035;
	breathing.duration = 2.4;
	breathing.autoreverses = YES;
	breathing.repeatCount = HUGE_VALF;
	breathing.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
	[self.pillView.layer addAnimation:breathing forKey:@"SyzygyBreathing"];
}

- (void)handleTap:(UITapGestureRecognizer *)gesture {
	if (gesture.state != UIGestureRecognizerStateEnded) {
		return;
	}

	self.expanded = !self.isExpanded;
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

- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture {
	if (gesture.state != UIGestureRecognizerStateBegan) {
		return;
	}

	UIImpactFeedbackGenerator *feedbackGenerator = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
	[feedbackGenerator prepare];
	[feedbackGenerator impactOccurred];

	[self.pillView.layer removeAnimationForKey:@"SyzygyBreathing"];
	[self.pillView.layer removeAnimationForKey:@"SyzygyHeartbeat"];

	CABasicAnimation *heartbeat = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
	heartbeat.fromValue = @1.0;
	heartbeat.toValue = @1.12;
	heartbeat.duration = 0.18;
	heartbeat.autoreverses = YES;
	heartbeat.repeatCount = 2.0;
	heartbeat.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
	heartbeat.delegate = self;
	[heartbeat setValue:@YES forKey:@"SyzygyHeartbeat"];
	[self.pillView.layer addAnimation:heartbeat forKey:@"SyzygyHeartbeat"];
}

- (void)animationDidStop:(CAAnimation *)animation finished:(BOOL)finished {
	if (finished && [[animation valueForKey:@"SyzygyHeartbeat"] boolValue]) {
		[self startBreathing];
	}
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
	self.statusLabel.text = [NSString stringWithFormat:@"Syzygy 0.1.4 · up %llus", (unsigned long long)uptime];
}

- (void)invalidate {
	[self.uptimeTimer invalidate];
	self.uptimeTimer = nil;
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
	gSyzygyDebugOutline = SyzygyBooleanPreference(CFSTR("DebugOutline"), YES);
	gSyzygyNotchBottom = SyzygyCGFloatPreference(CFSTR("NotchBottom"), 26.0, 12.0, 38.0);
	gSyzygyIslandWidth = SyzygyCGFloatPreference(CFSTR("IslandWidth"), 232.0, 180.0, 280.0);
	gSyzygyIslandHeight = SyzygyCGFloatPreference(CFSTR("IslandHeight"), 78.0, 40.0, 100.0);
	[gSyzygyOverlayWindow applyPreferences];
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
	NSLog(@"[Syzygy] installed version 0.1.4; debug outline %@", gSyzygyDebugOutline ? @"enabled" : @"disabled");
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
