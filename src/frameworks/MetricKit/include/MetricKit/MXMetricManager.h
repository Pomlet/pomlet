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

#import <Foundation/Foundation.h>
#import <os/log.h>

NS_ASSUME_NONNULL_BEGIN

@protocol MXMetricManagerSubscriber <NSObject>
@optional
- (void)didReceiveMetricPayloads:(NSArray *)payloads;
- (void)didReceiveDiagnosticPayloads:(NSArray *)payloads;
@end

@interface MXMetricManager : NSObject

@property (readonly, strong) NSArray *pastPayloads;
@property (readonly, strong) NSArray *pastDiagnosticPayloads;
@property (class, readonly, strong) MXMetricManager *sharedManager;

+ (os_log_t)makeLogHandleWithCategory:(NSString *)category;
- (void)addSubscriber:(id<MXMetricManagerSubscriber>)subscriber;
- (void)removeSubscriber:(id<MXMetricManagerSubscriber>)subscriber;

@end

NS_ASSUME_NONNULL_END
