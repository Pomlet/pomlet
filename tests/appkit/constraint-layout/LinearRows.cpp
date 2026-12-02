#include "LayoutModel.h"
#include <cstdio>
#include <limits>
#include <stdexcept>
#include <string>
using namespace pomlet_layout;

static void close(double actual, double expected, const char *name) {
    if (!std::isfinite(actual) || std::abs(actual - expected) > 1e-7) {
        std::fprintf(stderr, "FAIL %s actual=%.17g expected=%.17g\n", name, actual, expected);
        throw std::logic_error(name);
    }
}

static Relation relation(size_t first, Attribute attribute, size_t second,
        Attribute secondAttribute, double constant = 0, double priority = 1000,
        kiwi::RelationalOperator operation = kiwi::OP_EQ) {
    Relation result;
    result.first = first;
    result.firstAttribute = attribute;
    result.second = second;
    result.secondAttribute = secondAttribute;
    result.constant = constant;
    result.priority = priority;
    result.operation = operation;
    return result;
}

static Model stack() {
    Model model;
    Node root;
    root.frame = {0, 0, 200, 40};
    model.nodes.push_back(root);
    const double widths[] = {50, 30, 10};
    const double heights[] = {20, 10, 15};
    for (size_t i = 0; i != 3; ++i) {
        Node child;
        child.parent = 0;
        child.intrinsic = {{widths[i], heights[i]}};
        model.nodes.push_back(child);
        const size_t node = i + 1;
        model.relations.push_back(relation(node, Attribute::centerY, 0, Attribute::centerY, 0, 260));
        model.relations.push_back(relation(node, Attribute::top, 0, Attribute::top, 0, 1000, kiwi::OP_GE));
        model.relations.push_back(relation(0, Attribute::bottom, node, Attribute::bottom, 0, 1000, kiwi::OP_GE));
        model.relations.push_back(relation(node, Attribute::top, 0, Attribute::top, 0, std::nextafter(250.0f, 0.0f)));
        model.relations.push_back(relation(0, Attribute::bottom, node, Attribute::bottom, 0, std::nextafter(250.0f, 0.0f)));
        if (i)
            model.relations.push_back(relation(node, Attribute::left, node - 1, Attribute::right, 8));
    }
    model.relations.push_back(relation(1, Attribute::left, 0, Attribute::left));
    model.relations.push_back(relation(0, Attribute::right, 3, Attribute::right));
    return model;
}

static void nativeSizing(bool proportional) {
    Model model = stack();
    model.scalarCount = 1;
    const double weights[] = {50, 30, 10};
    for (size_t i = 0; i != 3; ++i) {
        LinearRow row;
        row.anchors = {{i + 1, Attribute::width, 1}};
        row.scalars = {{0, proportional ? -weights[i] : -1}};
        row.priority = 260;
        model.linearRows.push_back(row);
    }
    RootRequest fitting;
    fitting.assigned = false;
    const Result free = model.solve(fitting);
    close(free.width, proportional ? 106 : 166, "native three-child fitting width");
    close(free.height, 20, "native three-child fitting height");

    RootRequest assigned;
    assigned.width = 200;
    assigned.height = 40;
    const Result fixed = model.solve(assigned);
    const double expectedX[2][3] = {{0, 69, 139}, {0, 110, 180}};
    const double expectedWidth[2][3] = {{61, 62, 61}, {102, 62, 20}};
    const double heights[] = {20, 10, 15};
    double x = 0;
    for (size_t i = 0; i != 3; ++i) {
        const Rect& frame = fixed.frames[i + 1];
        const double width = proportional ? 184 * weights[i] / 90 : 184.0 / 3;
        close(frame.width, width, "unrounded shared-ideal width");
        close(frame.x, x, "unrounded sequence x");
        close(frame.height, heights[i], "native child height");
        close(frame.y, (40 - heights[i]) / 2, "unrounded centerY alignment");
        // Native edge quantization is checked after the raw affine result.
        close(std::floor(frame.x + 0.5), expectedX[proportional][i], "native rounded x");
        close(std::floor(frame.x + frame.width + 0.5) - std::floor(frame.x + 0.5),
            expectedWidth[proportional][i], "native rounded width");
        x += width + 8;
    }
    std::printf("PASS native three-child %s shared Ideal; fitting=%.0fx%.0f\n",
        proportional ? "proportional" : "equal", free.width, free.height);
}

static void nativeCenterGroup() {
    Model model = stack();
    const double softEdge = std::nextafter(250.0f, 0.0f);
    std::vector<Relation> soft;
    for (auto& relation : model.relations) {
        if (relation.firstAttribute == Attribute::left && relation.first >= 2) {
            Relation preferred = relation;
            preferred.priority = relation.first == 2 ? 749.99f : 749.98f;
            soft.push_back(preferred);
            relation.operation = kiwi::OP_GE;
        } else if ((relation.first == 1 && relation.firstAttribute == Attribute::left) ||
                   (relation.first == 0 && relation.firstAttribute == Attribute::right)) {
            Relation preferred = relation;
            preferred.priority = softEdge;
            soft.push_back(preferred);
            relation.operation = kiwi::OP_GE;
        }
    }
    model.relations.insert(model.relations.end(), soft.begin(), soft.end());
    LinearRow center;
    center.anchors = {{1, Attribute::left, 0.5}, {3, Attribute::right, 0.5},
        {0, Attribute::centerX, -1}};
    center.priority = 260;
    model.linearRows.push_back(center);
    RootRequest request;
    request.assigned = false;
    const Result fitting = model.solve(request);
    close(fitting.width, 106, "native three-child center fitting");
    close(fitting.height, 20, "native three-child center fitting height");
    request.assigned = true;
    request.width = 200;
    request.height = 40;
    const Result fixed = model.solve(request);
    const double expectedX[] = {47, 105, 143};
    const double expectedWidth[] = {50, 30, 10};
    for (size_t i = 0; i != 3; ++i) {
        close(fixed.frames[i + 1].x, expectedX[i], "native center-group x");
        close(fixed.frames[i + 1].width, expectedWidth[i], "native center-group width");
    }
    std::puts("PASS native three-anchor center group; fitting=106x20");
}

static void negativeScalar() {
    Model model;
    model.nodes.resize(1);
    model.scalarCount = 2; // The second auxiliary has no constraints at all.
    LinearRow scalar;
    scalar.scalars = {{0, 1}};
    scalar.constant = -5;
    LinearRow width;
    width.anchors = {{0, Attribute::width, 1}};
    width.scalars = {{0, 1}};
    model.linearRows = {scalar, width};
    RootRequest request;
    request.assigned = false;
    close(model.solve(request).width, 5, "negative scalar is unconstrained by geometry bounds");
    std::puts("PASS negative and unused auxiliary scalars have no implicit bounds/stays");
}

static void weightedObjective() {
    Model model;
    model.nodes.resize(4);
    model.scalarCount = 1;
    const double fixed[] = {0, 100, 3000};
    const double weights[] = {1, 10, 100};
    for (size_t i = 0; i != 3; ++i) {
        model.nodes[i + 1].parent = 0;
        model.relations.push_back(relation(i + 1, Attribute::width, noParent, Attribute::none, fixed[i]));
        LinearRow row;
        row.anchors = {{i + 1, Attribute::width, 1}};
        row.scalars = {{0, -weights[i]}};
        row.priority = 260;
        model.linearRows.push_back(row);
    }
    LinearRow observe;
    observe.anchors = {{0, Attribute::width, 1}};
    observe.scalars = {{0, -1}};
    observe.priority = 259;
    model.linearRows.push_back(observe);
    RootRequest request;
    request.assigned = false;
    // Raw residual weights choose Ideal30. Dividing rows by1/10/100 would
    // change the objective and choose10. Shared scalar elimination is unsafe.
    close(model.solve(request).width, 30, "preserve original L1 coefficients");
    std::puts("PASS conflicting three-child raw weighted objective");
}

static void invalidInputs() {
    for (unsigned operation = 0; operation != 6; ++operation) {
        Model model;
        model.nodes.resize(1);
        model.scalarCount = 1;
        LinearRow row;
        switch (operation) {
            case 0: row.anchors = {{1, Attribute::width, 1}}; break;
            case 1: row.scalars = {{1, 1}}; break;
            case 2: row.anchors = {{0, Attribute::width, std::numeric_limits<double>::quiet_NaN()}}; break;
            case 3: row.scalars = {{0, std::numeric_limits<double>::infinity()}}; break;
            case 4: row.constant = std::numeric_limits<double>::infinity(); break;
            case 5: row.operation = static_cast<kiwi::RelationalOperator>(999); break;
        }
        model.linearRows.push_back(row);
        bool caught = false;
        try { model.solve(RootRequest()); }
        catch (const std::invalid_argument&) { caught = true; }
        if (!caught)
            throw std::logic_error("invalid linear row was accepted");
    }
    std::puts("PASS invalid indices, nonfinite terms/constant, unknown relation");
}

static void residualGuard() {
    Model model;
    model.nodes.resize(1);
    model.scalarCount = 1;
    LinearRow fixed;
    fixed.scalars = {{0, 1}};
    fixed.constant = 1e9;
    LinearRow ratio;
    ratio.anchors = {{0, Attribute::width, 1}};
    ratio.scalars = {{0, -1e-9}};
    model.linearRows = {fixed, ratio};
    bool caught = false;
    RootRequest request;
    request.assigned = false;
    try { model.solve(request); }
    catch (const std::runtime_error& failure) {
        caught = std::string(failure.what()) == "required constraint residual exceeds numerical tolerance";
    }
    if (!caught)
        throw std::logic_error("linear-row numerical violation was accepted");
    std::puts("PASS linear/scalar rows share required residual guard");
}

int main() {
    nativeSizing(false);
    nativeSizing(true);
    nativeCenterGroup();
    negativeScalar();
    weightedObjective();
    invalidInputs();
    residualGuard();
}
