#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <Preferences/PSSliderTableCell.h>

@interface SyzygySliderCell : PSSliderTableCell
@end

@implementation SyzygySliderCell {
	UILabel *_nameLabel;
	UILabel *_valueLabel;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier specifier:(PSSpecifier *)specifier {
	self = [super initWithStyle:style reuseIdentifier:reuseIdentifier specifier:specifier];
	if (!self) {
		return nil;
	}

	[specifier setProperty:@56.0 forKey:@"height"];

	_nameLabel = [[UILabel alloc] init];
	_nameLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
	_nameLabel.textColor = UIColor.labelColor;
	_nameLabel.text = specifier.name;

	_valueLabel = [[UILabel alloc] init];
	_valueLabel.font = [UIFont monospacedDigitSystemFontOfSize:12.0 weight:UIFontWeightRegular];
	_valueLabel.textColor = UIColor.secondaryLabelColor;
	_valueLabel.text = [NSString stringWithFormat:@"%.0f", [[specifier performGetter] floatValue]];

	UIStackView *sliderStack = [[UIStackView alloc] initWithArrangedSubviews:@[self.control, _valueLabel]];
	sliderStack.axis = UILayoutConstraintAxisHorizontal;
	sliderStack.alignment = UIStackViewAlignmentCenter;
	sliderStack.spacing = 8.0;

	UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[_nameLabel, sliderStack]];
	stack.axis = UILayoutConstraintAxisVertical;
	stack.spacing = 2.0;
	stack.translatesAutoresizingMaskIntoConstraints = NO;
	[self.contentView addSubview:stack];

	[NSLayoutConstraint activateConstraints:@[
		[stack.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:4.0],
		[stack.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:15.0],
		[stack.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-15.0],
		[stack.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-4.0],
		[sliderStack.widthAnchor constraintEqualToAnchor:stack.widthAnchor]
	]];

	[self.control addTarget:self action:@selector(syzygy_sliderChanged:) forControlEvents:UIControlEventValueChanged];
	return self;
}

- (void)syzygy_sliderChanged:(UISlider *)slider {
	_valueLabel.text = [NSString stringWithFormat:@"%.0f", slider.value];
}

@end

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
