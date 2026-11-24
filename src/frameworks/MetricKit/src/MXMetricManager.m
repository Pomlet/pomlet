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

#import <MetricKit/MXMetricManager.h>

// Darling collects no metrics: subscribers are accepted and never receive a payload.
@implementation MXMetricManager

+ (MXMetricManager *)sharedManager
{
    static MXMetricManager *manager;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        manager = [[MXMetricManager alloc] init];
    });
    return manager;
}

+ (os_log_t)makeLogHandleWithCategory:(NSString *)category
{
    return os_log_create("com.apple.metrickit.log", [category UTF8String]);
}

- (NSArray *)pastPayloads
{
    return @[];
}

- (NSArray *)pastDiagnosticPayloads
{
    return @[];
}

- (void)addSubscriber:(id<MXMetricManagerSubscriber>)subscriber
{
}

- (void)removeSubscriber:(id<MXMetricManagerSubscriber>)subscriber
{
}

@end
