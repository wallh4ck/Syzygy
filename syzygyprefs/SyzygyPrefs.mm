#import <Preferences/PSListController.h>

@interface SyzygyPrefsListController : PSListController
@end

@implementation SyzygyPrefsListController

- (NSArray *)specifiers {
	if (!_specifiers) {
		_specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
	}

	return _specifiers;
}

@end
