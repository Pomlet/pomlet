#include "LayoutModel.h"
#include <cassert>
#include <cmath>
#include <cstdio>
using namespace pomlet_layout;

static Relation width(size_t node, double value, double priority = 1000) {
    Relation row;
    row.first = node;
    row.firstAttribute = Attribute::width;
    row.constant = value;
    row.priority = priority;
    return row;
}

int main() {
    Model model;
    Node root;
    root.frame = Rect(0, 0, 400, 200);
    model.nodes.push_back(root);
    Node child;
    child.parent = 0;
    model.nodes.push_back(child);
    model.relations.push_back(width(0, 500));
    model.relations.push_back(width(1, 100));
    model.relations.push_back(width(1, 200));
    model.relations.push_back(width(1, 300, 750));
    RootRequest request;
    request.width = 400;
    request.height = 200;
    bool rejected = false;
    try { model.solve(request); }
    catch (const kiwi::UnsatisfiableConstraint&) { rejected = true; }
    assert(rejected);

    request.recoverRequiredConflicts = true;
    Result result = model.solve(request);
    assert(result.width == 400 && result.height == 200);
    assert(result.frames[1].width == 100);
    assert((result.brokenRelations == std::vector<size_t>{0, 2}));
    assert(result.brokenLinearRows.empty());
    assert(model.relations[0].priority == 1000 && model.relations[2].constant == 200);

    model.relations[0].constant = 400;
    model.relations[2].constant = 100;
    result = model.solve(request);
    assert(result.brokenRelations.empty() && result.frames[1].width == 100);

    LinearRow affine;
    affine.anchors.emplace_back(1, Attribute::width, 1);
    affine.constant = 150;
    model.linearRows.push_back(affine);
    result = model.solve(request);
    assert(result.brokenRelations.empty());
    assert((result.brokenLinearRows == std::vector<size_t>{0}));
    assert(result.frames[1].width == 100);
    std::puts("PASS required conflict recovery preserves native geometry, independent rows, priorities and input metadata");
}
