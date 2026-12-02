#include "LexicographicSolver.h"
#include <cstdio>
#include <stdexcept>

static void close(double actual, double expected) {
    if (!std::isfinite(actual) || std::abs(actual - expected) > 1e-7) {
        std::fprintf(stderr, "FAIL actual=%.17g expected=%.17g\n", actual, expected);
        throw std::runtime_error("lexicographic aggregate error");
    }
}

static void optima(const std::vector<pomlet::PriorityOptimum>& actual,
        double first, double last) {
    if (actual.size() != 2)
        throw std::runtime_error("priority groups changed");
    close(actual[0].priority, 750);
    close(actual[0].totalError, first);
    close(actual[1].priority, 250);
    close(actual[1].totalError, last);
}

static void signedEqualityResiduals() {
    for (double sign : {-1.0, 1.0}) {
        kiwi::Variable x;
        pomlet::LexicographicProblem problem;
        problem.add(sign * x >= 3);
        problem.add(x == sign, 750);
        problem.add(x == 0, 250);
        optima(problem.solve(), 2, 3);
        close(x.value(), sign * 3);
    }
    std::puts("PASS positive and negative equality residuals");
}

static void lowerPriorityOptimalFace() {
    kiwi::Variable x;
    pomlet::LexicographicProblem problem;
    problem.add(x == 0, 750);
    problem.add(x == 10, 750);
    problem.add(x == 7, 250);
    optima(problem.solve(), 10, 0);
    close(x.value(), 7);
    std::puts("PASS lower priority selects within aggregate equality optimum");
}

static void mixedRelations() {
    for (double sign : {-1.0, 1.0}) {
        kiwi::Variable x;
        pomlet::LexicographicProblem problem;
        problem.add(x == 0, 750);
        problem.add(sign * x >= 4, 750);
        problem.add(sign * x <= 2, 750);
        problem.add(x == sign, 250);
        optima(problem.solve(), 4, 0);
        close(x.value(), sign);
    }
    std::puts("PASS mixed equality and both inequality directions");
}

static void constantEqualityResiduals() {
    kiwi::Variable x;
    pomlet::LexicographicProblem problem;
    problem.add(kiwi::Expression(3) == 0, 750);
    problem.add(kiwi::Expression(-4) == 0, 750);
    problem.add(x == 2, 250);
    optima(problem.solve(), 7, 0);
    close(x.value(), 2);
    std::puts("PASS positive and negative constant equality residuals");
}

static void feasibleEqualityGroup() {
    kiwi::Variable x;
    pomlet::LexicographicProblem problem;
    problem.add(x == 2, 750);
    problem.add(x == 0, 250);
    optima(problem.solve(), 0, 2);
    close(x.value(), 2);
    std::puts("PASS jointly feasible equality group remains exact");
}

static void independentComponents() {
    kiwi::Variable x, y, requiredOnly;
    pomlet::LexicographicProblem problem;
    problem.add(requiredOnly == 12);
    problem.add(x == 0, 750);
    problem.add(x == 10, 750);
    problem.add(y >= 4);
    problem.add(y == 0, 750);
    problem.add(kiwi::Expression(-3) == 0, 750);
    problem.add(x == 7, 250);
    problem.add(y == 6, 250);
    optima(problem.solve(), 17, 2);
    close(x.value(), 7);
    close(y.value(), 4);
    close(requiredOnly.value(), 12);
    std::puts("PASS independent components preserve aggregate errors and optimal faces");
}

static void optionalConnection() {
    kiwi::Variable x, y;
    pomlet::LexicographicProblem problem;
    problem.add(x == 0);
    problem.add(y == 10);
    problem.add(x == y, 750);
    problem.add(kiwi::Expression(2) == 0, 250);
    optima(problem.solve(), 10, 2);
    close(x.value(), 0);
    close(y.value(), 10);
    std::puts("PASS optional relations connect components");
}

static void unsatisfiableComponent() {
    kiwi::Variable x;
    pomlet::LexicographicProblem problem;
    problem.add(x == 1);
    problem.add(kiwi::Expression(1) == 0);
    try {
        problem.solve();
    } catch (const kiwi::UnsatisfiableConstraint&) {
        std::puts("PASS a constant required contradiction rejects the whole problem");
        return;
    }
    throw std::runtime_error("required constant contradiction was ignored");
}

int main() {
    signedEqualityResiduals();
    lowerPriorityOptimalFace();
    mixedRelations();
    constantEqualityResiduals();
    feasibleEqualityGroup();
    independentComponents();
    optionalConnection();
    unsatisfiableComponent();
}
