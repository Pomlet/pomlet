/*
 This file is part of Darling.

 Copyright (C) 2022 Darling Team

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
#import <AppKit/NSWindow.h>

@class ASWebAuthenticationSession;
@protocol ASWebAuthenticationPresentationContextProviding;

typedef NSWindow *ASPresentationAnchor;
typedef void (^ASWebAuthenticationSessionCompletionHandler)(NSURL *callbackURL, NSError *error);

extern NSString * const ASWebAuthenticationSessionErrorDomain;

typedef NS_ENUM(NSInteger, ASWebAuthenticationSessionErrorCode) {
    ASWebAuthenticationSessionErrorCodeCanceledLogin = 1,
    ASWebAuthenticationSessionErrorCodePresentationContextNotProvided = 2,
    ASWebAuthenticationSessionErrorCodePresentationContextInvalid = 3,
};

@interface ASWebAuthenticationSession : NSObject {
@private
    NSURL *_URL;
    NSString *_callbackURLScheme;
    ASWebAuthenticationSessionCompletionHandler _completionHandler;
    id _presentationContextProvider;
    id _transport;
    NSUInteger _state;
    BOOL _prefersEphemeralWebBrowserSession;
    BOOL _accepted;
}
- (instancetype)initWithURL:(NSURL *)URL
         callbackURLScheme:(NSString *)callbackURLScheme
         completionHandler:(ASWebAuthenticationSessionCompletionHandler)completionHandler;
@property(nonatomic, weak) id<ASWebAuthenticationPresentationContextProviding> presentationContextProvider;
@property(nonatomic) BOOL prefersEphemeralWebBrowserSession;
@property(nonatomic, readonly) BOOL canStart;
- (BOOL)start;
- (void)cancel;
@end

@protocol ASWebAuthenticationPresentationContextProviding <NSObject>
- (ASPresentationAnchor)presentationAnchorForWebAuthenticationSession:(ASWebAuthenticationSession *)session;
@end
