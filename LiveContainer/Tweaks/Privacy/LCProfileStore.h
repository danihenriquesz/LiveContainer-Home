#pragma once
#import <Foundation/Foundation.h>

// Version 1 is a binary plist. Only the host edits profiles. Read and write
// calls are serialized by the same interprocess lock as group reservations.
@interface LCProfileStore : NSObject
@property(nonatomic, readonly, copy) NSString *directory;
- (instancetype)initWithDirectory:(NSString *)directory;
- (NSDictionary *)createForContainer:(NSString *)owner metadata:(NSDictionary *)settings;
- (NSDictionary *)readProfile:(NSString *)profileID owner:(NSString *)owner;
- (NSDictionary *)saveProfile:(NSDictionary *)profile expectedRevision:(NSInteger)revision;
@end

NSDictionary *LCReadDictionary(NSString *path);
BOOL LCWriteDictionary(NSDictionary *dictionary, NSString *path);
BOOL LCValidUUID(id value);
