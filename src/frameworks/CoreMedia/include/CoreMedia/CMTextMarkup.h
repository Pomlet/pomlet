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

#ifndef _CoreMedia_CMTextMarkup_H_
#define _CoreMedia_CMTextMarkup_H_

#include <CoreMedia/CMBase.h>
#include <CoreFoundation/CoreFoundation.h>

CM_EXPORT const CFStringRef kCMTextMarkupAlignmentType_End;
CM_EXPORT const CFStringRef kCMTextMarkupAlignmentType_Left;
CM_EXPORT const CFStringRef kCMTextMarkupAlignmentType_Middle;
CM_EXPORT const CFStringRef kCMTextMarkupAlignmentType_Right;
CM_EXPORT const CFStringRef kCMTextMarkupAlignmentType_Start;
CM_EXPORT const CFStringRef kCMTextMarkupAttribute_Alignment;
CM_EXPORT const CFStringRef kCMTextMarkupAttribute_BackgroundColorARGB;
CM_EXPORT const CFStringRef kCMTextMarkupAttribute_BaseFontSizePercentageRelativeToVideoHeight;
CM_EXPORT const CFStringRef kCMTextMarkupAttribute_BoldStyle;
CM_EXPORT const CFStringRef kCMTextMarkupAttribute_CharacterBackgroundColorARGB;
CM_EXPORT const CFStringRef kCMTextMarkupAttribute_CharacterEdgeStyle;
CM_EXPORT const CFStringRef kCMTextMarkupAttribute_FontFamilyName;
CM_EXPORT const CFStringRef kCMTextMarkupAttribute_FontFamilyNameList;
CM_EXPORT const CFStringRef kCMTextMarkupAttribute_ForegroundColorARGB;
CM_EXPORT const CFStringRef kCMTextMarkupAttribute_GenericFontFamilyName;
CM_EXPORT const CFStringRef kCMTextMarkupAttribute_ItalicStyle;
CM_EXPORT const CFStringRef kCMTextMarkupAttribute_OrthogonalLinePositionPercentageRelativeToWritingDirection;
CM_EXPORT const CFStringRef kCMTextMarkupAttribute_RelativeFontSize;
CM_EXPORT const CFStringRef kCMTextMarkupAttribute_TextPositionPercentageRelativeToWritingDirection;
CM_EXPORT const CFStringRef kCMTextMarkupAttribute_UnderlineStyle;
CM_EXPORT const CFStringRef kCMTextMarkupAttribute_VerticalLayout;
CM_EXPORT const CFStringRef kCMTextMarkupAttribute_WritingDirectionSizePercentage;
CM_EXPORT const CFStringRef kCMTextMarkupCharacterEdgeStyle_Depressed;
CM_EXPORT const CFStringRef kCMTextMarkupCharacterEdgeStyle_DropShadow;
CM_EXPORT const CFStringRef kCMTextMarkupCharacterEdgeStyle_None;
CM_EXPORT const CFStringRef kCMTextMarkupCharacterEdgeStyle_Raised;
CM_EXPORT const CFStringRef kCMTextMarkupCharacterEdgeStyle_Uniform;
CM_EXPORT const CFStringRef kCMTextMarkupEdgeStyle_;
CM_EXPORT const CFStringRef kCMTextMarkupEdgeStyle_None;
CM_EXPORT const CFStringRef kCMTextMarkupGenericFontName_;
CM_EXPORT const CFStringRef kCMTextMarkupGenericFontName_Casual;
CM_EXPORT const CFStringRef kCMTextMarkupGenericFontName_Cursive;
CM_EXPORT const CFStringRef kCMTextMarkupGenericFontName_Default;
CM_EXPORT const CFStringRef kCMTextMarkupGenericFontName_Fantasy;
CM_EXPORT const CFStringRef kCMTextMarkupGenericFontName_Monospace;
CM_EXPORT const CFStringRef kCMTextMarkupGenericFontName_MonospaceSansSerif;
CM_EXPORT const CFStringRef kCMTextMarkupGenericFontName_MonospaceSerif;
CM_EXPORT const CFStringRef kCMTextMarkupGenericFontName_ProportionalSansSerif;
CM_EXPORT const CFStringRef kCMTextMarkupGenericFontName_ProportionalSerif;
CM_EXPORT const CFStringRef kCMTextMarkupGenericFontName_SansSerif;
CM_EXPORT const CFStringRef kCMTextMarkupGenericFontName_Serif;
CM_EXPORT const CFStringRef kCMTextMarkupGenericFontName_SmallCapital;
CM_EXPORT const CFStringRef kCMTextVerticalLayout_LeftToRight;
CM_EXPORT const CFStringRef kCMTextVerticalLayout_RightToLeft;

#endif
