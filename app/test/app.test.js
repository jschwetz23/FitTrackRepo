// Unit tests - run with `npm test` (uses Node's built-in test runner, no installs)
const test = require("node:test");
const assert = require("node:assert");
const { calculate, validate, toMetric } = require("../lib/calculator");
const { buildPlan, validatePlanInput } = require("../lib/exercisePlans");

const base = { units: "metric", weight: 80, heightCm: 180, age: 25, sex: "male", activity: "moderate", goal: "maintain" };

test("Mifflin-St Jeor BMR matches hand calculation", () => {
  // 10*80 + 6.25*180 - 5*25 + 5 = 800 + 1125 - 125 + 5 = 1805
  const r = calculate(base);
  assert.strictEqual(r.bmr, 1805);
  assert.strictEqual(r.tdee, Math.round(1805 * 1.55)); // 2798
});

test("goal adjusts calories: cut -500, bulk +300", () => {
  const m = calculate(base).targetCalories;
  assert.strictEqual(calculate({ ...base, goal: "cut" }).targetCalories, m - 500);
  assert.strictEqual(calculate({ ...base, goal: "bulk" }).targetCalories, m + 300);
});

test("imperial conversion: 5'10\" 176 lb", () => {
  const { kg, cm } = toMetric({ units: "imperial", weight: 176, heightFt: 5, heightIn: 10 });
  assert.ok(Math.abs(cm - 177.8) < 0.01);
  assert.ok(Math.abs(kg - 79.83) < 0.01);
});

test("safety floor clamps very low cut targets and warns", () => {
  const r = calculate({ units: "metric", weight: 45, heightCm: 150, age: 60, sex: "female", activity: "sedentary", goal: "cut" });
  assert.strictEqual(r.targetCalories, 1200);
  assert.ok(r.warnings.length >= 1);
});

test("validation rejects bad input", () => {
  assert.ok(validate({ ...base, age: 12 }).length > 0);
  assert.ok(validate({ ...base, goal: "shred" }).length > 0);
  assert.ok(validate({ ...base, weight: 5 }).length > 0);
  assert.deepStrictEqual(validate(base), []);
});

test("workout plan has 7 days with the right number of workouts", () => {
  for (const days of [3, 4, 5]) {
    const p = buildPlan({ goal: "bulk", experience: "intermediate", days });
    assert.strictEqual(p.week.length, 7);
    assert.strictEqual(p.week.filter((d) => d.type === "workout").length, days);
  }
});

test("home equipment swaps exercises", () => {
  const gym = buildPlan({ goal: "cut", experience: "beginner", days: 3, equipment: "gym" });
  const home = buildPlan({ goal: "cut", experience: "beginner", days: 3, equipment: "home" });
  assert.notDeepStrictEqual(gym.week[0].exercises[0].name, home.week[0].exercises[0].name);
});

test("plan validation", () => {
  assert.ok(validatePlanInput({ goal: "cut", experience: "pro", days: 3 }).length > 0);
  assert.deepStrictEqual(validatePlanInput({ goal: "cut", experience: "beginner", days: 4 }), []);
});
