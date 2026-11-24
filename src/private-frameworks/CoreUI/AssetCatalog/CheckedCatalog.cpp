#include "CheckedCatalog.h"

#include <bom/bom.h>
#include <bom/bom_format.h>
#include <car/car_format.h>

#include <algorithm>
#include <cstring>
#include <cmath>
#include <limits>
#include <map>
#include <set>
#include <utility>

namespace car {
namespace {

static_assert(sizeof(double) == 8 && std::numeric_limits<double>::is_iec559,
    "COLR components require IEEE 754 binary64");

const size_t archiveLimit = 64 * 1024 * 1024;
const size_t indexLimit = 262144;
const size_t treeEntryLimit = 65536;
const size_t atlasCacheLimit = 16 * 1024 * 1024;

enum class TreeKind { Facet, Rendition, Appearance };
const uint32_t appearanceAttribute = 7;

struct Span {
    size_t offset;
    size_t size;
};

uint16_t le16(const uint8_t* p)
{
    return uint16_t(p[0]) | uint16_t(p[1]) << 8;
}

uint32_t le32(const uint8_t* p)
{
    return uint32_t(le16(p)) | uint32_t(le16(p + 2)) << 16;
}

uint16_t be16(const uint8_t* p)
{
    return uint16_t(p[1]) | uint16_t(p[0]) << 8;
}

uint32_t be32(const uint8_t* p)
{
    return uint32_t(be16(p + 2)) | uint32_t(be16(p)) << 16;
}

bool fail(CatalogError value, CatalogError* error)
{
    if (error)
        *error = value;

    return false;
}

bool contains(size_t total, size_t offset, size_t count)
{
    return offset <= total && count <= total - offset;
}

void borrowedMemoryFree(struct bom_context_memory*)
{
}

struct BOMDeleter {
    void operator()(bom_context* context) const { bom_free(context); }
};

struct TreeDeleter {
    void operator()(bom_tree_context* context) const { bom_tree_free(context); }
};

}

struct CheckedCatalog::Impl {
    std::vector<uint8_t> archive;
    std::vector<Span> indices;
    std::map<std::string, uint32_t> variables;
    std::vector<uint32_t> keyIdentifiers;
    std::unique_ptr<bom_context, BOMDeleter> bom;
    std::map<std::string, Span> facets;
    std::map<std::string, uint16_t> appearances;
    std::map<std::vector<uint16_t>, Span> renditions;
    std::multimap<uint16_t, std::vector<uint16_t>> byIdentifier;
    std::map<std::vector<uint16_t>, DecodedBitmap> atlasCache;
    size_t cachedBytes = 0;

    const uint8_t* data(Span span) const { return archive.data() + span.offset; }

    bool block(uint32_t index, Span* output) const
    {
        if (index >= indices.size() || !indices[index].size)
            return false;

        *output = indices[index];
        return true;
    }

    bool variable(const char* name, Span* output) const
    {
        auto found = variables.find(name);
        return found != variables.end() && block(found->second, output);
    }

    bool validateEnvelope(CatalogError* error)
    {
        if (archive.size() > archiveLimit)
            return fail(CatalogError::LimitExceeded, error);

        if (archive.size() < sizeof(bom_header) ||
            std::memcmp(archive.data(), "BOMStore", 8) || be32(archive.data() + 8) != 1)
            return fail(CatalogError::NotCatalog, error);

        const size_t io = be32(archive.data() + 16);
        const size_t il = be32(archive.data() + 20);
        const size_t vo = be32(archive.data() + 24);
        const size_t vl = be32(archive.data() + 28);
        if (!contains(archive.size(), io, il) || il < sizeof(bom_index_header) ||
            !contains(archive.size(), vo, vl) || vl < sizeof(bom_variables))
            return fail(CatalogError::Malformed, error);

        const size_t count = be32(archive.data() + io);
        if (count > indexLimit)
            return fail(CatalogError::LimitExceeded, error);

        if (count > (il - sizeof(bom_index_header)) / sizeof(bom_index))
            return fail(CatalogError::Malformed, error);

        indices.reserve(count);
        for (size_t i = 0; i < count; ++i) {
            const uint8_t* index = archive.data() + io + sizeof(bom_index_header) + i * sizeof(bom_index);
            Span span = {be32(index), be32(index + 4)};
            if (!contains(archive.size(), span.offset, span.size))
                return fail(CatalogError::Malformed, error);

            indices.push_back(span);
        }

        const size_t variableCount = be32(archive.data() + vo);
        if (variableCount > 128)
            return fail(CatalogError::LimitExceeded, error);

        size_t cursor = sizeof(bom_variables);
        for (size_t i = 0; i < variableCount; ++i) {
            if (!contains(vl, cursor, sizeof(bom_variable)))
                return fail(CatalogError::Malformed, error);

            const uint8_t* value = archive.data() + vo + cursor;
            const uint32_t index = be32(value);
            const size_t length = value[4];
            cursor += sizeof(bom_variable);
            if (!length || !contains(vl, cursor, length) || index >= indices.size() ||
                std::memchr(archive.data() + vo + cursor, 0, length))
                return fail(CatalogError::Malformed, error);

            std::string name(reinterpret_cast<const char*>(archive.data() + vo + cursor), length);
            if (!variables.emplace(name, index).second)
                return fail(CatalogError::Malformed, error);

            cursor += length;
        }

        Span header;
        Span keyFormat;
        if (!variable("CARHEADER", &header) || header.size < sizeof(car_header) ||
            std::memcmp(data(header), "RATC", 4) || !variable("KEYFORMAT", &keyFormat) ||
            keyFormat.size < sizeof(car_key_format) || std::memcmp(data(keyFormat), "tmfk", 4))
            return fail(CatalogError::Malformed, error);

        if (le32(data(header) + 8) != 17)
            return fail(CatalogError::Unsupported, error);

        const size_t keys = le32(data(keyFormat) + 8);
        if (!keys || keys > 128)
            return fail(CatalogError::LimitExceeded, error);

        if (keys > (keyFormat.size - sizeof(car_key_format)) / sizeof(uint32_t))
            return fail(CatalogError::Malformed, error);

        std::set<uint32_t> unique;
        for (size_t i = 0; i < keys; ++i) {
            const uint32_t id = le32(data(keyFormat) + sizeof(car_key_format) + i * sizeof(uint32_t));
            if (!unique.insert(id).second)
                return fail(CatalogError::Malformed, error);

            keyIdentifiers.push_back(id);
        }

        if (!unique.count(car_attribute_identifier_identifier) ||
            !unique.count(car_attribute_identifier_scale))
            return fail(CatalogError::Unsupported, error);

        return true;
    }

    bool validateEntry(TreeKind kind, Span key, Span value, CatalogError* error) const
    {
        if (kind == TreeKind::Appearance) {
            if (!key.size || key.size > 1024 || std::memchr(data(key), 0, key.size) || value.size != 2)
                return fail(CatalogError::Malformed, error);

            return true;
        }

        if (kind == TreeKind::Facet) {
            if (!key.size || key.size > 1024 || std::memchr(data(key), 0, key.size) ||
                value.size < sizeof(car_facet_value))
                return fail(CatalogError::Malformed, error);

            const size_t pairs = le16(data(value) + 4);
            if (pairs > 128 || pairs > (value.size - sizeof(car_facet_value)) / sizeof(car_attribute_pair))
                return fail(CatalogError::Malformed, error);

            std::set<uint16_t> unique;
            for (size_t i = 0; i < pairs; ++i) {
                if (!unique.insert(le16(data(value) + sizeof(car_facet_value) + i * sizeof(car_attribute_pair))).second)
                    return fail(CatalogError::Malformed, error);
            }

            return true;
        }

        if (key.size != keyIdentifiers.size() * sizeof(car_rendition_key) ||
            value.size < sizeof(car_rendition_value) || std::memcmp(data(value), "ISTC", 4))
            return fail(CatalogError::Malformed, error);

        const size_t info = le32(data(value) + offsetof(car_rendition_value, info_len));
        if (!contains(value.size, sizeof(car_rendition_value), info))
            return fail(CatalogError::Malformed, error);

        size_t cursor = 0;
        while (cursor < info) {
            if (!contains(info, cursor, sizeof(car_rendition_info_header)))
                return fail(CatalogError::Malformed, error);

            const uint8_t* entry = data(value) + sizeof(car_rendition_value) + cursor;
            const size_t length = le32(entry + 4);
            cursor += sizeof(car_rendition_info_header);
            if (!contains(info, cursor, length))
                return fail(CatalogError::Malformed, error);

            cursor += length;
        }

        return true;
    }

    // Validate precisely the existing libbom iterator's one root descent and
    // forward-linked leaves. No second B-tree lookup implementation is used.
    bool validateTree(const char* name, TreeKind kind, CatalogError* error) const
    {
        Span tree;
        if (!variable(name, &tree) || tree.size < sizeof(bom_tree) ||
            std::memcmp(data(tree), "tree", 4) || be32(data(tree) + 4) != 1)
            return fail(CatalogError::Malformed, error);

        const size_t declared = be32(data(tree) + 16);
        if (declared > treeEntryLimit)
            return fail(CatalogError::LimitExceeded, error);

        uint32_t nodeIndex = be32(data(tree) + 8);
        Span node;
        if (!block(nodeIndex, &node) || node.size < sizeof(bom_tree_entry))
            return fail(CatalogError::Malformed, error);

        const uint16_t rootKind = be16(data(node));
        if (rootKind > 1)
            return fail(CatalogError::Malformed, error);

        std::set<uint32_t> rootChildren;
        if (!rootKind) {
            const size_t children = size_t(be16(data(node) + 2)) + 1;
            if (children > (node.size - sizeof(bom_tree_entry)) / sizeof(bom_tree_entry_indexes))
                return fail(CatalogError::Malformed, error);

            for (size_t i = 0; i < children; ++i) {
                const uint32_t child = be32(data(node) + sizeof(bom_tree_entry) + i * sizeof(bom_tree_entry_indexes));
                if (child == nodeIndex || !rootChildren.insert(child).second)
                    return fail(CatalogError::Malformed, error);
            }

            nodeIndex = be32(data(node) + sizeof(bom_tree_entry));
        }

        std::set<uint32_t> visited;
        size_t total = 0;
        uint32_t previousNode = 0;
        std::vector<uint8_t> previousKey;
        while (nodeIndex) {
            if (visited.size() >= treeEntryLimit)
                return fail(CatalogError::LimitExceeded, error);

            if (!visited.insert(nodeIndex).second || !block(nodeIndex, &node) ||
                node.size < sizeof(bom_tree_entry))
                return fail(CatalogError::Malformed, error);

            if (be16(data(node)) != 1)
                return fail(CatalogError::Unsupported, error);

            const size_t count = be16(data(node) + 2);
            if (count > (node.size - sizeof(bom_tree_entry)) / sizeof(bom_tree_entry_indexes) ||
                count > treeEntryLimit - total || be32(data(node) + 8) != previousNode)
                return fail(CatalogError::Malformed, error);

            for (size_t i = 0; i < count; ++i) {
                const uint8_t* pair = data(node) + sizeof(bom_tree_entry) + i * sizeof(bom_tree_entry_indexes);
                Span key;
                Span value;
                if (!block(be32(pair + 4), &key) || !block(be32(pair), &value))
                    return fail(CatalogError::Malformed, error);

                if (!validateEntry(kind, key, value, error))
                    return false;

                std::vector<uint8_t> bytes(data(key), data(key) + key.size);
                if (!previousKey.empty() && !(previousKey < bytes))
                    return fail(CatalogError::Malformed, error);

                previousKey = std::move(bytes);
            }

            total += count;
            previousNode = nodeIndex;
            nodeIndex = be32(data(node) + 4);
        }

        if (total != declared || (!rootKind && visited != rootChildren))
            return fail(CatalogError::Malformed, error);

        if (kind == TreeKind::Rendition) {
            Span header;
            if (!variable("CARHEADER", &header) || le32(data(header) + 16) != total)
                return fail(CatalogError::Malformed, error);
        }

        return true;
    }

    bool metadata(Span value, RasterFormat* format, RasterColorSpace* space,
        BitmapGeometry* geometry, CatalogError* error) const
    {
        if (le32(data(value) + 4) != 1)
            return fail(CatalogError::Unsupported, error);

        const uint32_t pixel = le32(data(value) + 24);
        const uint32_t color = le32(data(value) + 28) & 15;
        if (pixel == car_rendition_value_pixel_format_argb && color == 1) {
            *format = RasterFormat::BGRA8;
            *space = RasterColorSpace::SRGB;
        } else if (pixel == car_rendition_value_pixel_format_ga8 && color == 2) {
            *format = RasterFormat::GA8;
            *space = RasterColorSpace::GenericGrayGamma22;
        } else {
            return fail(CatalogError::Unsupported, error);
        }

        *geometry = {le32(data(value) + 12), le32(data(value) + 16)};
        if (!geometry->width || !geometry->height)
            return fail(CatalogError::Malformed, error);

        return true;
    }

    bool resolve(const std::vector<uint16_t>& key,
        std::set<std::vector<uint16_t>>& visited, DecodedBitmap* output,
        RasterColorSpace* space, CatalogError* error)
    {
        if (visited.size() >= 8)
            return fail(CatalogError::LimitExceeded, error);

        if (!visited.insert(key).second)
            return fail(CatalogError::Malformed, error);

        auto found = renditions.find(key);
        if (found == renditions.end())
            return fail(CatalogError::Malformed, error);

        const Span value = found->second;
        RasterFormat format;
        BitmapGeometry geometry;
        if (!metadata(value, &format, space, &geometry, error))
            return false;

        const uint16_t layout = le16(data(value) + 36);
        const size_t info = le32(data(value) + offsetof(car_rendition_value, info_len));
        const size_t payloadOffset = sizeof(car_rendition_value) + info;
        const size_t payloadBytes = value.size - payloadOffset;
        if (le32(data(value) + 172) != 1 || le32(data(value) + 176) != 0 ||
            le32(data(value) + 180) != payloadBytes)
            return fail(CatalogError::Unsupported, error);

        if (layout == car_rendition_value_layout_internal_link) {
            if (payloadBytes)
                return fail(CatalogError::Unsupported, error);

            Span reference = {};
            for (size_t cursor = 0; cursor < info;) {
                const uint8_t* entry = data(value) + sizeof(car_rendition_value) + cursor;
                const size_t length = le32(entry + 4);
                if (le32(entry) == car_rendition_info_magic_reference) {
                    if (reference.size)
                        return fail(CatalogError::Malformed, error);

                    reference = {value.offset + sizeof(car_rendition_value) + cursor + 8, length};
                }

                cursor += sizeof(car_rendition_info_header) + length;
            }

            if (reference.size < 30 || std::memcmp(data(reference), "KLNI", 4) ||
                le32(data(reference) + 4) != 0 || le16(data(reference) + 24) != 12 ||
                le16(data(reference) + 28) != 0)
                return fail(CatalogError::Unsupported, error);

            const size_t keyBytes = le16(data(reference) + 26);
            if (!keyBytes || keyBytes % sizeof(car_attribute_pair) || keyBytes != reference.size - 30)
                return fail(CatalogError::Malformed, error);

            std::map<uint16_t, uint16_t> attributes;
            for (size_t i = 0; i < keyBytes; i += sizeof(car_attribute_pair)) {
                const uint8_t* pair = data(reference) + 30 + i;
                const uint16_t id = le16(pair);
                const uint16_t value = le16(pair + 2);
                // Native compact atlas keys include a final zero pair in their byte count.
                if (!id && !value && i + sizeof(car_attribute_pair) == keyBytes)
                    continue;

                if (!id || std::find(keyIdentifiers.begin(), keyIdentifiers.end(), id) == keyIdentifiers.end() ||
                    !attributes.emplace(id, value).second)
                    return fail(CatalogError::Malformed, error);
            }

            std::vector<uint16_t> target;
            for (uint32_t id : keyIdentifiers) {
                if (id > UINT16_MAX)
                    return fail(CatalogError::Unsupported, error);

                auto attribute = attributes.find(uint16_t(id));
                target.push_back(attribute == attributes.end() ? 0 : attribute->second);
            }

            BottomOriginRect rect = {le32(data(reference) + 8), le32(data(reference) + 12),
                le32(data(reference) + 16), le32(data(reference) + 20)};
            if (rect.width != geometry.width || rect.height != geometry.height)
                return fail(CatalogError::Malformed, error);

            DecodedBitmap atlas;
            RasterColorSpace atlasSpace;
            if (!resolve(target, visited, &atlas, &atlasSpace, error))
                return false;

            if (atlas.format != format || atlasSpace != *space)
                return fail(CatalogError::Malformed, error);

            LosslessError decodeError;
            if (!CropBottomOrigin(atlas, rect, output, &decodeError))
                return fail(CatalogError::Malformed, error);

            return true;
        }

        // Native linked lossless atlases use layout 1004, absent from old libcar enums.
        if (layout != 1004)
            return fail(CatalogError::Unsupported, error);

        auto cached = atlasCache.find(key);
        if (cached != atlasCache.end()) {
            *output = cached->second;
            return true;
        }

        const uint8_t* payload = data(value) + payloadOffset;
        if (payloadBytes < sizeof(car_rendition_data_header1) ||
            std::memcmp(payload, "MLEC", 4) || (le32(payload + 4) & ~uint32_t(2)) || le32(payload + 8) != 11)
            return fail(CatalogError::Unsupported, error);

        if (le32(payload + 12) != payloadBytes - sizeof(car_rendition_data_header1))
            return fail(CatalogError::Malformed, error);

        DecodedBitmap decoded;
        LosslessError decodeError;
        if (!DecodeDmp2(payload + sizeof(car_rendition_data_header1),
                payloadBytes - sizeof(car_rendition_data_header1), geometry, format,
                &decoded, &decodeError)) {
            const CatalogError mapped = decodeError == LosslessError::LimitExceeded ?
                CatalogError::LimitExceeded : decodeError == LosslessError::Unsupported ?
                CatalogError::Unsupported : CatalogError::DecodeFailed;
            return fail(mapped, error);
        }

        if (decoded.pixels.size() <= atlasCacheLimit) {
            if (atlasCache.size() >= 64 || decoded.pixels.size() > atlasCacheLimit - cachedBytes) {
                atlasCache.clear();
                cachedBytes = 0;
            }

            cachedBytes += decoded.pixels.size();
            atlasCache.emplace(key, decoded);
        }

        *output = std::move(decoded);
        return true;
    }

    bool color(const std::string& name, NamedColorAppearance appearance,
        NamedColor* output, CatalogError* error) const
    {
        if (!output || name.empty() || name.size() > 1024 || name.find(char(0)) != std::string::npos ||
            (appearance != NamedColorAppearance::Default && appearance != NamedColorAppearance::DarkAqua))
            return fail(CatalogError::InvalidArgument, error);

        auto facet = facets.find(name);
        if (facet == facets.end())
            return fail(CatalogError::NotFound, error);

        const uint8_t* value = data(facet->second);
        std::map<uint16_t, uint16_t> attributes;
        for (size_t i = 0; i < le16(value + 4); ++i) {
            const uint8_t* pair = value + sizeof(car_facet_value) + i * sizeof(car_attribute_pair);
            const uint16_t id = le16(pair);
            if (std::find(keyIdentifiers.begin(), keyIdentifiers.end(), id) == keyIdentifiers.end())
                return fail(CatalogError::Unsupported, error);

            attributes.emplace(id, le16(pair + 2));
        }
        auto identifier = attributes.find(car_attribute_identifier_identifier);
        if (identifier == attributes.end())
            return fail(CatalogError::Unsupported, error);

        const bool hasAppearance = std::find(keyIdentifiers.begin(), keyIdentifiers.end(),
            appearanceAttribute) != keyIdentifiers.end();
        auto systemAppearance = appearances.find("NSAppearanceNameSystem");
        auto darkAppearance = appearances.find("NSAppearanceNameDarkAqua");
        if (hasAppearance && systemAppearance == appearances.end())
            return fail(CatalogError::Unsupported, error);

        using Key = std::vector<uint16_t>;
        std::vector<Key> matches;
        std::vector<Key> defaults;
        std::vector<Key> darkMatches;
        std::vector<Key> darkDefaults;
        auto range = byIdentifier.equal_range(identifier->second);
        for (auto candidate = range.first; candidate != range.second; ++candidate) {
            const Key& key = candidate->second;
            bool matchesFacet = true;
            bool defaultTraits = true;
            uint16_t candidateAppearance = 0;
            for (size_t i = 0; i < keyIdentifiers.size(); ++i) {
                const uint32_t id = keyIdentifiers[i];
                auto attribute = id <= UINT16_MAX ? attributes.find(uint16_t(id)) : attributes.end();
                if (attribute != attributes.end()) {
                    matchesFacet = matchesFacet && key[i] == attribute->second;
                } else if (id != car_attribute_identifier_scale && id != appearanceAttribute) {
                    defaultTraits = defaultTraits && key[i] == 0;
                }
                if (id == appearanceAttribute)
                    candidateAppearance = key[i];
            }
            if (!matchesFacet)
                continue;

            if (!hasAppearance || candidateAppearance == systemAppearance->second) {
                matches.push_back(key);
                if (defaultTraits)
                    defaults.push_back(key);
            }
            if (hasAppearance && darkAppearance != appearances.end() && candidateAppearance == darkAppearance->second) {
                darkMatches.push_back(key);
                if (defaultTraits)
                    darkDefaults.push_back(key);
            }
        }
        // An any-appearance color is reused when the facet has no dedicated dark rendition.
        const bool useDark = appearance == NamedColorAppearance::DarkAqua && !darkMatches.empty();
        const auto& preferred = useDark ? darkDefaults : defaults;
        const auto& candidates = useDark ? darkMatches : matches;
        const auto& selected = preferred.empty() ? candidates : preferred;
        if (selected.empty())
            return fail(CatalogError::NotFound, error);
        if (selected.size() != 1)
            return fail(CatalogError::AmbiguousVariant, error);

        const Span rendition = renditions.at(selected.front());
        const uint8_t* header = data(rendition);
        if (le32(header + 4) != 1 || le32(header + 8) != 0 || le32(header + 24) != 0 || le16(header + 36) != 1009)
            return fail(CatalogError::Unsupported, error);
        if (le32(header + 12) || le32(header + 16) || le32(header + 172) != 1 || le32(header + 176))
            return fail(CatalogError::Malformed, error);

        const size_t payloadOffset = sizeof(car_rendition_value) + le32(header + 168);
        const size_t payloadBytes = rendition.size - payloadOffset;
        if (payloadBytes < 16 || le32(header + 180) != payloadBytes)
            return fail(CatalogError::Malformed, error);

        const uint8_t* payload = header + payloadOffset;
        if (std::memcmp(payload, "RLOC", 4))
            return fail(CatalogError::Malformed, error);
        if (le32(payload + 4) != 1 || le32(payload + 8) != 1)
            return fail(CatalogError::Unsupported, error);
        if (le32(payload + 12) != 4 || payloadBytes != 48)
            return fail(CatalogError::Malformed, error);

        NamedColor result = {NamedColorSpace::SRGB, {}};
        for (size_t i = 0; i < 4; ++i) {
            const uint8_t* component = payload + 16 + i * 8;
            const uint64_t bits = uint64_t(le32(component)) | uint64_t(le32(component + 4)) << 32;
            std::memcpy(result.components + i, &bits, sizeof(bits));
            if (!std::isfinite(result.components[i]) || result.components[i] < 0 || result.components[i] > 1)
                return fail(CatalogError::Malformed, error);
        }
        *output = result;
        if (error)
            *error = CatalogError::None;

        return true;
    }

    bool representations(const std::string& name, uint32_t desiredScale,
        std::vector<RasterRepresentation>* output, CatalogError* error)
    {
        if (!output || name.empty() || name.size() > 1024 || name.find(char(0)) != std::string::npos)
            return fail(CatalogError::InvalidArgument, error);

        auto facet = facets.find(name);
        if (facet == facets.end())
            return fail(CatalogError::NotFound, error);

        const uint8_t* value = data(facet->second);
        const size_t count = le16(value + 4);
        std::map<uint16_t, uint16_t> attributes;
        for (size_t i = 0; i < count; ++i) {
            const uint8_t* pair = value + sizeof(car_facet_value) + i * sizeof(car_attribute_pair);
            const uint16_t id = le16(pair);
            if (std::find(keyIdentifiers.begin(), keyIdentifiers.end(), id) == keyIdentifiers.end())
                return fail(CatalogError::Unsupported, error);

            attributes.emplace(id, le16(pair + 2));
        }

        auto identifier = attributes.find(car_attribute_identifier_identifier);
        if (identifier == attributes.end())
            return fail(CatalogError::Unsupported, error);

        using Key = std::vector<uint16_t>;
        std::map<Key, std::vector<Key>> families;
        auto defaultFamily = families.end();
        auto range = byIdentifier.equal_range(identifier->second);
        for (auto candidate = range.first; candidate != range.second; ++candidate) {
            const auto& key = candidate->second;
            Key family = key;
            uint16_t scale = 0;
            bool matches = true;
            bool defaultTraits = true;
            for (size_t i = 0; i < keyIdentifiers.size(); ++i) {
                const uint32_t id = keyIdentifiers[i];
                if (id == car_attribute_identifier_scale) {
                    scale = key[i];
                    family[i] = 0;
                }

                auto attribute = id <= UINT16_MAX ? attributes.find(uint16_t(id)) : attributes.end();
                if (attribute != attributes.end()) {
                    matches = matches && key[i] == attribute->second;
                } else if (id != car_attribute_identifier_scale) {
                    defaultTraits = defaultTraits && key[i] == 0;
                }
            }
            if (!matches || (scale != 1 && scale != 2))
                continue;

            auto inserted = families.emplace(std::move(family), std::vector<Key>());
            inserted.first->second.push_back(key);
            if (defaultTraits)
                defaultFamily = inserted.first;
        }

        if (families.empty())
            return fail(CatalogError::NotFound, error);
        if (defaultFamily == families.end() && families.size() != 1)
            return fail(CatalogError::AmbiguousVariant, error);
        auto selected = defaultFamily == families.end() ? families.begin() : defaultFamily;

        std::vector<RasterRepresentation> result;
        std::set<uint16_t> scales;
        for (const auto& key : selected->second) {
            uint16_t scale = 0;
            for (size_t i = 0; i < keyIdentifiers.size(); ++i) {
                if (keyIdentifiers[i] == car_attribute_identifier_scale)
                    scale = key[i];
            }
            if (desiredScale && uint32_t(scale) * 100 != desiredScale)
                continue;
            if (!scales.insert(scale).second)
                return fail(CatalogError::AmbiguousVariant, error);

            const Span rendition = renditions.at(key);
            if (le32(data(rendition) + 20) != uint32_t(scale) * 100)
                return fail(CatalogError::Malformed, error);

            RasterRepresentation representation;
            representation.scaleHundredths = uint32_t(scale) * 100;
            std::set<std::vector<uint16_t>> visited;
            if (!resolve(key, visited, &representation.bitmap, &representation.colorSpace, error))
                return false;

            result.push_back(std::move(representation));
        }

        if (result.empty())
            return fail(desiredScale ? CatalogError::NotFound : CatalogError::Unsupported, error);

        std::sort(result.begin(), result.end(), [](const RasterRepresentation& a, const RasterRepresentation& b) {
            return a.scaleHundredths < b.scaleHundredths;
        });
        *output = std::move(result);
        if (error)
            *error = CatalogError::None;

        return true;
    }

    static void collect(bom_tree_context*, void* key, size_t keySize,
        void* value, size_t valueSize, void* context)
    {
        auto self = static_cast<Impl*>(context);
        Span span = {size_t(static_cast<uint8_t*>(value) - self->archive.data()), valueSize};
        if (self->collectingKind == TreeKind::Appearance) {
            self->appearances.emplace(std::string(static_cast<char*>(key), keySize),
                le16(static_cast<const uint8_t*>(value)));
            return;
        }
        if (self->collectingKind == TreeKind::Facet) {
            self->facets.emplace(std::string(static_cast<char*>(key), keySize), span);
            return;
        }

        std::vector<uint16_t> tuple;
        uint16_t identifier = 0;
        for (size_t i = 0; i < self->keyIdentifiers.size(); ++i) {
            const uint16_t v = le16(static_cast<uint8_t*>(key) + i * sizeof(uint16_t));
            tuple.push_back(v);
            if (self->keyIdentifiers[i] == car_attribute_identifier_identifier)
                identifier = v;
        }

        self->renditions.emplace(tuple, span);
        self->byIdentifier.emplace(identifier, std::move(tuple));
    }

    TreeKind collectingKind = TreeKind::Rendition;

    bool collectTree(const char* name)
    {
        std::unique_ptr<bom_tree_context, TreeDeleter> tree(bom_tree_alloc_load(bom.get(), name));
        if (!tree)
            return false;

        bom_tree_iterate(tree.get(), collect, this);
        return true;
    }
};

CheckedCatalog::CheckedCatalog(std::unique_ptr<Impl> impl) : impl_(std::move(impl))
{
}

CheckedCatalog::~CheckedCatalog() = default;

std::unique_ptr<CheckedCatalog> CheckedCatalog::Open(
    std::vector<uint8_t> archive, CatalogError* error)
{
    std::unique_ptr<Impl> impl(new Impl);
    impl->archive = std::move(archive);
    if (!impl->validateEnvelope(error) || !impl->validateTree("FACETKEYS", TreeKind::Facet, error) ||
        !impl->validateTree("RENDITIONS", TreeKind::Rendition, error))
        return nullptr;

    if (impl->variables.count("APPEARANCEKEYS") &&
        !impl->validateTree("APPEARANCEKEYS", TreeKind::Appearance, error))
        return nullptr;

    struct bom_context_memory memory = {impl->archive.data(), impl->archive.size(),
        nullptr, borrowedMemoryFree, nullptr};
    impl->bom.reset(bom_alloc_load(memory));
    if (!impl->bom) {
        fail(CatalogError::Malformed, error);
        return nullptr;
    }

    impl->collectingKind = TreeKind::Facet;
    if (!impl->collectTree("FACETKEYS")) {
        fail(CatalogError::Malformed, error);
        return nullptr;
    }

    impl->collectingKind = TreeKind::Rendition;
    if (!impl->collectTree("RENDITIONS")) {
        fail(CatalogError::Malformed, error);
        return nullptr;
    }

    if (impl->variables.count("APPEARANCEKEYS")) {
        impl->collectingKind = TreeKind::Appearance;
        if (!impl->collectTree("APPEARANCEKEYS")) {
            fail(CatalogError::Malformed, error);
            return nullptr;
        }
        auto system = impl->appearances.find("NSAppearanceNameSystem");
        auto dark = impl->appearances.find("NSAppearanceNameDarkAqua");
        if (system != impl->appearances.end() && dark != impl->appearances.end() && system->second == dark->second) {
            fail(CatalogError::Malformed, error);
            return nullptr;
        }
    }

    if (error)
        *error = CatalogError::None;

    return std::unique_ptr<CheckedCatalog>(new CheckedCatalog(std::move(impl)));
}

bool CheckedCatalog::representationsNamed(const std::string& name,
    std::vector<RasterRepresentation>* output, CatalogError* error)
{
    return impl_->representations(name, 0, output, error);
}

bool CheckedCatalog::representationNamed(const std::string& name, uint32_t scale,
    RasterRepresentation* output, CatalogError* error)
{
    if (!output || (scale != 100 && scale != 200))
        return fail(CatalogError::InvalidArgument, error);

    std::vector<RasterRepresentation> representations;
    if (!impl_->representations(name, scale, &representations, error))
        return false;

    *output = std::move(representations.front());
    return true;
}

bool CheckedCatalog::colorNamed(const std::string& name, NamedColor* output, CatalogError* error)
{
    return colorNamed(name, NamedColorAppearance::Default, output, error);
}

bool CheckedCatalog::colorNamed(const std::string& name, NamedColorAppearance appearance,
    NamedColor* output, CatalogError* error)
{
    return impl_->color(name, appearance, output, error);
}

}
