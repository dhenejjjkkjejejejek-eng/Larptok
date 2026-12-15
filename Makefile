TARGET := iphone:clang:16.5
include $(THEOS)/makefiles/common.mk

TWEAK_NAME = Larptok
Larptok_FILES = Tweak.m LTManager.m LTSetupViewController.m
Larptok_FRAMEWORKS = UIKit Foundation
Larptok_CFLAGS = -fobjc-arc \
	-Wno-unused-variable \
	-Wno-unused-value \
	-Wno-deprecated-declarations \
	-Wno-nullability-completeness \
	-Wno-unused-function \
	-Wno-incompatible-pointer-types \
	-Wno-unused-property-ivar

include $(THEOS_MAKE_PATH)/tweak.mk
