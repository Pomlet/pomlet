#include <kiwi/row.h>
#include <array>
#include <cstdio>
#include <stdexcept>

using kiwi::impl::Row;
using kiwi::impl::Symbol;

static Symbol symbol(unsigned id) {
    return Symbol(Symbol::External, id + 1);
}

static void equal(double actual, double expected) {
    if (actual != expected)
        throw std::runtime_error("row algebra changed");
}

static void checkSparseAddition() {
    for (unsigned seed = 0; seed < 100; seed++) {
        Row left(3), right(-5);
        std::array<double, 64> a{}, b{};
        for (unsigned i = 0; i < a.size(); i++) {
            a[i] = ((i + seed) % 3 == 0) ? ((int)((i * 7 + seed) % 17) - 8) * 0.125 : 0;
            b[i] = ((i + seed) % 5 == 0) ? ((int)((i * 3 + seed) % 17) - 8) * 0.125 : 0;
            left.insert(symbol(i), a[i]);
            right.insert(symbol(i), b[i]);
        }
        for (double scale : {-2.0, -1.0, 0.0, 0.5, 2.0}) {
            Row result(left);
            result.insert(right, scale);
            equal(result.constant(), 3 - 5 * scale);
            unsigned count = 0;
            for (unsigned i = 0; i < a.size(); i++) {
                double expected = a[i] + b[i] * scale;
                equal(result.coefficientFor(symbol(i)), expected);
                count += expected != 0;
                equal(right.coefficientFor(symbol(i)), b[i]);
            }
            if (result.cells().size() != count)
                throw std::runtime_error("cancelled coefficients were retained");
        }
    }
    std::puts("PASS interleaved sparse sums, overlap, cancellation and source preservation");
}

static void checkSmallRowsAndAliasing() {
    Row constant(4), single(2), destination(1);
    single.insert(symbol(1), 3);
    destination.insert(constant, -2);
    equal(destination.constant(), -7);
    if (!destination.cells().empty())
        throw std::runtime_error("constant insertion added cells");
    destination.insert(single, 2);
    equal(destination.constant(), -3);
    equal(destination.coefficientFor(symbol(1)), 6);
    destination.insert(destination, -1);
    equal(destination.constant(), 0);
    if (!destination.cells().empty())
        throw std::runtime_error("single-cell self cancellation failed");

    single.insert(symbol(2), -4);
    single.insert(symbol(3), 5);
    single.insert(single, -1);
    equal(single.constant(), 0);
    if (!single.cells().empty())
        throw std::runtime_error("multi-cell self cancellation failed");
    std::puts("PASS empty, constant and single-cell rows, including self cancellation");
}

static void checkNearZeroAndKeyIdentity() {
    Row destination, source;
    destination.insert(symbol(0), 1e20);
    destination.insert(symbol(1), 1);
    destination.solveFor(symbol(0));
    source.insert(symbol(2), 2);
    source.insert(symbol(3), 3);
    destination.insert(source, 1e-20);
    equal(destination.coefficientFor(symbol(1)), -1e-20);
    if (destination.cells().size() != 1)
        throw std::runtime_error("near-zero insertion changed untouched cells");

    Row left, right;
    left.insert(Symbol(Symbol::External, 77), 2);
    right.insert(Symbol(Symbol::Slack, 77), 3);
    right.insert(Symbol(Symbol::Slack, 78), 4);
    left.insert(right);
    equal(left.coefficientFor(Symbol(Symbol::External, 77)), 5);
    if (left.cells().begin()->first.type() != Symbol::External)
        throw std::runtime_error("an existing key was replaced");
    std::puts("PASS near-zero pruning and existing symbol identity");
}

int main() {
    checkSparseAddition();
    checkSmallRowsAndAliasing();
    checkNearZeroAndKeyIdentity();
}
