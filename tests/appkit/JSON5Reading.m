// Reads JSON5 with NSJSONReadingJSON5Allowed (macOS 12) and pins the number types both modes return.
// Inputs follow the JSON5 specification and its examples (https://spec.json5.org, json5.org; MIT
// License, Copyright (c) 2017 Aseem Kishore and Jordan Tucker). Unless a case says otherwise, the
// expected values were observed on macOS 27.2.1 (26B131, arm64).
#import <Foundation/Foundation.h>
#include <math.h>
#include <stdio.h>

enum {
    Strict = 0,
    Mutable = NSJSONReadingMutableContainers,
    Fragments = NSJSONReadingFragmentsAllowed,
    JSON5 = NSJSONReadingJSON5Allowed,
};

typedef struct {
    const char *name;
    NSJSONReadingOptions options;
    const char *input;
    const char *expected; // NULL when reading fails
} Case;

static const Case cases[] = {
    {"json5.org example", JSON5,
     "{\n"
     "  // comments\n"
     "  unquoted: 'and you can quote me on that',\n"
     "  singleQuotes: 'I can use \"double quotes\" here',\n"
     "  lineBreaks: \"Look, Mom! \\\n"
     "No \\\\n's!\",\n"
     "  hexadecimal: 0xdecaf,\n"
     "  leadingDecimalPoint: .8675309, andTrailing: 8675309.,\n"
     "  positiveSign: +1,\n"
     "  trailingComma: 'in objects', andIn: ['arrays',],\n"
     "  \"backwardsCompatible\": \"with JSON\",\n"
     "}\n",
     "{\"andIn\":[\"arrays\"],\"andTrailing\":8675309<q>,\"backwardsCompatible\":\"with JSON\","
     "\"hexadecimal\":912559<q>,\"leadingDecimalPoint\":0.8675309<d>,\"lineBreaks\":\"Look, Mom! \\u000aNo \\n's!\","
     "\"positiveSign\":1<q>,\"singleQuotes\":\"I can use \"double quotes\" here\",\"trailingComma\":\"in objects\","
     "\"unquoted\":\"and you can quote me on that\"}"},

    {"strict integers", Strict, "[1, -1, 0, -0, 9223372036854775807, 9223372036854775808, -9223372036854775808, 18446744073709551615]",
     "[1<q>,-1<q>,0<q>,0<q>,9223372036854775807<q>,9223372036854775808<Q>,-9223372036854775808<q>,18446744073709551615<Q>]"},
    {"strict doubles", Strict, "[0.5, -0.0, 1e2, 1E+2, 2e-0, 1e-400, 0.12345678901234567]",
     "[0.5<d>,-0<d>,100<d>,100<d>,2<d>,0<d>,0.1234567890123457<d>]"},
    {"strict beyond 64 bits is decimal", Strict, "[18446744073709551616, -9223372036854775809]",
     "[18446744073709551616<D>,-9223372036854775809<D>]"},
    {"strict beyond 17 digits is decimal", Strict, "[0.123456789012345678, 1.23456789012345678e5]",
     "[0.123456789012345678<D>,123456.789012345678<D>]"},
    {"strict double overflow", Strict, "[1.5e309]", NULL},
    {"strict leading zero", Strict, "[01]", NULL},
    {"strict trailing point", Strict, "[1.]", NULL},
    {"strict leading point", Strict, "[.5]", NULL},
    {"strict plus sign", Strict, "[+1]", NULL},
    {"strict hexadecimal", Strict, "[0x10]", NULL},
    {"strict Infinity", Strict, "[Infinity]", NULL},
    {"strict single quotes", Strict, "['a']", NULL},
    {"strict literals are case-sensitive", Strict, "[TRUE]", NULL},
    {"strict literals", Strict, "[true, false, null]", "[true,false,null]"},
    {"strict unquoted key", Strict, "{a:1}", NULL},
    {"strict number key", Strict, "{1:2}", NULL},
    {"strict comment", Strict, "[1] // c", NULL},
    {"strict raw tab in string", Strict, "[\"a\tb\"]", NULL},
    {"strict first duplicate key wins", Strict, "{\"a\":1,\"a\":2}", "{\"a\":1<q>}"},
    {"mutable last duplicate key wins", Mutable, "{\"a\":1,\"a\":2}", "{\"a\":2<q>}"},
    {"strict trailing commas", Strict, "[{\"a\":1,},]", "[{\"a\":1<q>}]"},

    {"hexadecimal", JSON5, "[0x1F, -0x10, +0x10, 0XFF, 0xFFFFFFFFFFFFFFFF, -0x8000000000000000]",
     "[31<q>,-16<q>,16<q>,255<q>,18446744073709551615<Q>,-9223372036854775808<q>]"},
    {"hexadecimal overflow", JSON5, "[0x10000000000000000]", NULL},
    {"hexadecimal underflow", JSON5, "[-0x8000000000000001]", NULL},
    {"hexadecimal without digits", JSON5, "[0x]", NULL},
    {"hexadecimal fraction", JSON5, "[0x1.5]", NULL},
    {"signs and points", JSON5, "[+1, .5, 5., 0., 5.e2, +.5e1]", "[1<q>,0.5<d>,5<q>,0<q>,500<d>,5<d>]"},
    {"Infinity and NaN", JSON5, "[Infinity, -Infinity, +Infinity, NaN, -NaN, +NaN]",
     "[inf<d>,-inf<d>,inf<d>,nan<d>,nan<d>,nan<d>]"},
    {"JSON5 leading zero", JSON5, "[01]", NULL},
    {"lone point", JSON5, "[.]", NULL},
    {"lone sign", JSON5, "[-]", NULL},
    {"point before exponent", JSON5, "[.e1]", NULL},
    {"exponent without digits", JSON5, "[1.e]", NULL},
    {"Infinity is case-sensitive", JSON5, "[infinity]", NULL},
    {"NaN followed by a digit", JSON5, "[NaN1]", NULL},
    {"digit separator", JSON5, "[1_000]", NULL},

    {"single-quoted strings", JSON5, "['single', 'it\\'s', \"\\x41\\u0042\", 'a\"b']", "[\"single\",\"it's\",\"AB\",\"a\"b\"]"},
    {"short hexadecimal escape", JSON5, "[\"\\x4\"]", NULL},
    {"invalid hexadecimal escape", JSON5, "[\"\\xg1\"]", NULL},
    // QUIRK: an escaped LF, CR or CRLF reads as one LF instead of being removed as the spec says.
    {"line continuation reads as LF", JSON5, "[\"a\\\nb\", \"c\\\r\nd\", 'e\\\rf']", "[\"a\\u000ab\",\"c\\u000ad\",\"e\\u000af\"]"},
    {"separators inside strings", JSON5, "[\"a\xe2\x80\xa8" "b\xe2\x80\xa9" "c\"]", "[\"a\\u2028b\\u2029c\"]"},
    {"raw line feed in string", JSON5, "[\"a\nb\"]", NULL},

    {"comments", JSON5, "/* lead */ [1, // one\n 2 /* two */,] // end", "[1<q>,2<q>]"},
    {"unterminated comment", JSON5, "[1] /* open", NULL},
    {"lone slash", JSON5, "[1] /", NULL},
    {"comment-only document", JSON5, "// only", NULL},

    {"unquoted keys", JSON5, "{a:1, $b:2, _c:3, 'd':4, \"e\":5, \xc3\xbc:6, \\u0066:7}",
     "{\"$b\":2<q>,\"_c\":3<q>,\"a\":1<q>,\"d\":4<q>,\"e\":5<q>,\"f\":7<q>,\"\\u00fc\":6<q>}"},
    // QUIRK: after its first character an unquoted key runs to white space, ':' or a comment.
    {"unquoted key runs to the colon", JSON5, "{a-b:1, a.b:2, a,b:3, a\\u002dc:4, a/*c*/:5}",
     "{\"a\":5<q>,\"a,b\":3<q>,\"a-b\":1<q>,\"a-c\":4<q>,\"a.b\":2<q>}"},
    {"keywords as keys", JSON5, "{true:1, null:2, Infinity:3}", "{\"Infinity\":3<q>,\"null\":2<q>,\"true\":1<q>}"},
    {"key starting with a digit", JSON5, "{1a:1}", NULL},
    {"key starting with a sign", JSON5, "{-a:1}", NULL},
    {"key with white space", JSON5, "{a b:1}", NULL},
    {"key without value", JSON5, "{a}", NULL},
    {"empty key", JSON5, "{:1}", NULL},

    {"JSON5 fragment needs the fragments option", JSON5, "5", NULL},
    {"JSON5 fragments", JSON5 | Fragments, "[/* c */ 'top', 5]", "[\"top\",5<q>]"},
    {"JSON5 string fragment", JSON5 | Fragments, "/* c */ 'top' // end", "\"top\""},

    // The JSON5 spec allows these; macOS 27.2.1 rejects them.
    {"spec: vertical tab, form feed and no-break space", JSON5, "[1,\v2,\f3,\xc2\xa0" "4]", "[1<q>,2<q>,3<q>,4<q>]"},
    {"spec: escapes", JSON5, "['\\v\\0\\a\\q']", "[\"\\u000b\\u0000aq\"]"},
    {"spec: digit escape", JSON5, "['\\1']", NULL},
    {"spec: zero escape before a digit", JSON5, "['\\01']", NULL},
};

static NSString *show(id object)
{
    if ([object isKindOfClass:[NSDictionary class]]) {
        NSMutableArray *parts = [NSMutableArray array];
        for (id key in [[object allKeys] sortedArrayUsingSelector:@selector(compare:)])
            [parts addObject:[NSString stringWithFormat:@"%@:%@", show(key), show([object objectForKey:key])]];
        return [NSString stringWithFormat:@"{%@}", [parts componentsJoinedByString:@","]];
    }
    if ([object isKindOfClass:[NSArray class]]) {
        NSMutableArray *parts = [NSMutableArray array];
        for (id value in object)
            [parts addObject:show(value)];
        return [NSString stringWithFormat:@"[%@]", [parts componentsJoinedByString:@","]];
    }
    if ([object isKindOfClass:[NSString class]]) {
        NSMutableString *text = [NSMutableString stringWithString:@"\""];
        for (NSUInteger idx = 0; idx < [object length]; idx++) {
            unichar c = [object characterAtIndex:idx];
            if (c < 0x20 || c > 0x7e)
                [text appendFormat:@"\\u%04x", c];
            else
                [text appendFormat:@"%C", c];
        }
        [text appendString:@"\""];
        return text;
    }
    if (object == [NSNull null])
        return @"null";
    NSNumber *yes = [NSNumber numberWithBool:YES], *no = [NSNumber numberWithBool:NO];
    if (object == yes || object == no)
        return object == yes ? @"true" : @"false";
    if ([object isKindOfClass:[NSDecimalNumber class]])
        return [NSString stringWithFormat:@"%@<D>", [object stringValue]];

    const char *type = [object objCType];
    if (*type == 'd' || *type == 'f') {
        double value = [object doubleValue];
        return isnan(value) ? @"nan<d>" : [NSString stringWithFormat:@"%.16g<d>", value];
    }
    if (*type == 'Q')
        return [NSString stringWithFormat:@"%llu<Q>", [object unsignedLongLongValue]];
    return [NSString stringWithFormat:@"%lld<q>", [object longLongValue]];
}

int main(void)
{
    @autoreleasepool {
        int failures = 0;

        for (size_t idx = 0; idx < sizeof(cases) / sizeof(cases[0]); idx++) {
            const Case *c = &cases[idx];
            NSData *data = [NSData dataWithBytes:c->input length:strlen(c->input)];
            NSError *error = nil;
            id object = [NSJSONSerialization JSONObjectWithData:data options:c->options error:&error];
            NSString *actual = object ? show(object) : nil;
            BOOL pass;

            if (c->expected == NULL)
                pass = object == nil && [error.domain isEqual:NSCocoaErrorDomain] && error.code == NSPropertyListReadCorruptError;
            else
                pass = [actual isEqual:@(c->expected)];

            printf("%s: %s => %s\n", pass ? "PASS" : "FAIL", c->name, actual ? actual.UTF8String : "error");
            if (!pass)
                failures++;
        }

        return failures ? 1 : 0;
    }
}
