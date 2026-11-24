/*
 This file is part of Darling.

 Copyright (C) 2026 Darling developers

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

#import <MetricKit/MXDiagnostic.h>

// Darling collects no diagnostics, so these classes are only ever named, never delivered.
@implementation MXDiagnostic

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    return [self init];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
}

- (NSString *)applicationVersion
{
    return [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"";
}

- (NSDictionary *)dictionaryRepresentation
{
    return @{};
}

- (NSData *)JSONRepresentation
{
    return [NSJSONSerialization dataWithJSONObject:[self dictionaryRepresentation] options:0 error:NULL];
}

@end

@implementation MXCPUExceptionDiagnostic
@end

@implementation MXCrashDiagnostic
@end

@implementation MXDiskWriteExceptionDiagnostic
@end

@implementation MXHangDiagnostic
@end
