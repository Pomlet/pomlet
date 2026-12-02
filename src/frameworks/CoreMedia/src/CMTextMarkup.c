/*
 This file is part of Darling.

 Copyright (C) 2026 Lubos Dolezel

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

// Text markup keys and values. Apps compare against the constants, never literal strings,
// so each value is its own name without the k.
#include <CoreMedia/CMTextMarkup.h>

const CFStringRef kCMTextMarkupAlignmentType_End = CFSTR("CMTextMarkupAlignmentType_End");
const CFStringRef kCMTextMarkupAlignmentType_Left = CFSTR("CMTextMarkupAlignmentType_Left");
const CFStringRef kCMTextMarkupAlignmentType_Middle = CFSTR("CMTextMarkupAlignmentType_Middle");
const CFStringRef kCMTextMarkupAlignmentType_Right = CFSTR("CMTextMarkupAlignmentType_Right");
const CFStringRef kCMTextMarkupAlignmentType_Start = CFSTR("CMTextMarkupAlignmentType_Start");
const CFStringRef kCMTextMarkupAttribute_Alignment = CFSTR("CMTextMarkupAttribute_Alignment");
const CFStringRef kCMTextMarkupAttribute_BackgroundColorARGB = CFSTR("CMTextMarkupAttribute_BackgroundColorARGB");
const CFStringRef kCMTextMarkupAttribute_BaseFontSizePercentageRelativeToVideoHeight = CFSTR("CMTextMarkupAttribute_BaseFontSizePercentageRelativeToVideoHeight");
const CFStringRef kCMTextMarkupAttribute_BoldStyle = CFSTR("CMTextMarkupAttribute_BoldStyle");
const CFStringRef kCMTextMarkupAttribute_CharacterBackgroundColorARGB = CFSTR("CMTextMarkupAttribute_CharacterBackgroundColorARGB");
const CFStringRef kCMTextMarkupAttribute_CharacterEdgeStyle = CFSTR("CMTextMarkupAttribute_CharacterEdgeStyle");
const CFStringRef kCMTextMarkupAttribute_FontFamilyName = CFSTR("CMTextMarkupAttribute_FontFamilyName");
const CFStringRef kCMTextMarkupAttribute_FontFamilyNameList = CFSTR("CMTextMarkupAttribute_FontFamilyNameList");
const CFStringRef kCMTextMarkupAttribute_ForegroundColorARGB = CFSTR("CMTextMarkupAttribute_ForegroundColorARGB");
const CFStringRef kCMTextMarkupAttribute_GenericFontFamilyName = CFSTR("CMTextMarkupAttribute_GenericFontFamilyName");
const CFStringRef kCMTextMarkupAttribute_ItalicStyle = CFSTR("CMTextMarkupAttribute_ItalicStyle");
const CFStringRef kCMTextMarkupAttribute_OrthogonalLinePositionPercentageRelativeToWritingDirection = CFSTR("CMTextMarkupAttribute_OrthogonalLinePositionPercentageRelativeToWritingDirection");
const CFStringRef kCMTextMarkupAttribute_RelativeFontSize = CFSTR("CMTextMarkupAttribute_RelativeFontSize");
const CFStringRef kCMTextMarkupAttribute_TextPositionPercentageRelativeToWritingDirection = CFSTR("CMTextMarkupAttribute_TextPositionPercentageRelativeToWritingDirection");
const CFStringRef kCMTextMarkupAttribute_UnderlineStyle = CFSTR("CMTextMarkupAttribute_UnderlineStyle");
const CFStringRef kCMTextMarkupAttribute_VerticalLayout = CFSTR("CMTextMarkupAttribute_VerticalLayout");
const CFStringRef kCMTextMarkupAttribute_WritingDirectionSizePercentage = CFSTR("CMTextMarkupAttribute_WritingDirectionSizePercentage");
const CFStringRef kCMTextMarkupCharacterEdgeStyle_Depressed = CFSTR("CMTextMarkupCharacterEdgeStyle_Depressed");
const CFStringRef kCMTextMarkupCharacterEdgeStyle_DropShadow = CFSTR("CMTextMarkupCharacterEdgeStyle_DropShadow");
const CFStringRef kCMTextMarkupCharacterEdgeStyle_None = CFSTR("CMTextMarkupCharacterEdgeStyle_None");
const CFStringRef kCMTextMarkupCharacterEdgeStyle_Raised = CFSTR("CMTextMarkupCharacterEdgeStyle_Raised");
const CFStringRef kCMTextMarkupCharacterEdgeStyle_Uniform = CFSTR("CMTextMarkupCharacterEdgeStyle_Uniform");
const CFStringRef kCMTextMarkupEdgeStyle_ = CFSTR("CMTextMarkupEdgeStyle_");
const CFStringRef kCMTextMarkupEdgeStyle_None = CFSTR("CMTextMarkupEdgeStyle_None");
const CFStringRef kCMTextMarkupGenericFontName_ = CFSTR("CMTextMarkupGenericFontName_");
const CFStringRef kCMTextMarkupGenericFontName_Casual = CFSTR("CMTextMarkupGenericFontName_Casual");
const CFStringRef kCMTextMarkupGenericFontName_Cursive = CFSTR("CMTextMarkupGenericFontName_Cursive");
const CFStringRef kCMTextMarkupGenericFontName_Default = CFSTR("CMTextMarkupGenericFontName_Default");
const CFStringRef kCMTextMarkupGenericFontName_Fantasy = CFSTR("CMTextMarkupGenericFontName_Fantasy");
const CFStringRef kCMTextMarkupGenericFontName_Monospace = CFSTR("CMTextMarkupGenericFontName_Monospace");
const CFStringRef kCMTextMarkupGenericFontName_MonospaceSansSerif = CFSTR("CMTextMarkupGenericFontName_MonospaceSansSerif");
const CFStringRef kCMTextMarkupGenericFontName_MonospaceSerif = CFSTR("CMTextMarkupGenericFontName_MonospaceSerif");
const CFStringRef kCMTextMarkupGenericFontName_ProportionalSansSerif = CFSTR("CMTextMarkupGenericFontName_ProportionalSansSerif");
const CFStringRef kCMTextMarkupGenericFontName_ProportionalSerif = CFSTR("CMTextMarkupGenericFontName_ProportionalSerif");
const CFStringRef kCMTextMarkupGenericFontName_SansSerif = CFSTR("CMTextMarkupGenericFontName_SansSerif");
const CFStringRef kCMTextMarkupGenericFontName_Serif = CFSTR("CMTextMarkupGenericFontName_Serif");
const CFStringRef kCMTextMarkupGenericFontName_SmallCapital = CFSTR("CMTextMarkupGenericFontName_SmallCapital");
const CFStringRef kCMTextVerticalLayout_LeftToRight = CFSTR("CMTextVerticalLayout_LeftToRight");
const CFStringRef kCMTextVerticalLayout_RightToLeft = CFSTR("CMTextVerticalLayout_RightToLeft");
