"""Generates test/fixtures/fsrs_reference.json from py-fsrs, the reference
FSRS implementation maintained by the Open Spaced Repetition project.

    python -m venv .venv && .venv/bin/pip install fsrs==6.3.4
    .venv/bin/python tool/fsrs_reference.py > test/fixtures/fsrs_reference.json

Each case is a scheduler configuration plus a list of reviews. A review is a
rating and an offset: the review happens `delay_hours` after the card's due
time (negative values review early). Fuzzing is disabled so the output is
deterministic.
"""

import json
from datetime import datetime, timedelta, timezone
from importlib.metadata import version

from fsrs import Card, Rating, Scheduler
from fsrs.scheduler import DEFAULT_PARAMETERS

START = datetime(2024, 1, 1, 9, 0, tzinfo=timezone.utc)
A, H, G, E = Rating.Again, Rating.Hard, Rating.Good, Rating.Easy

CUSTOM_PARAMETERS = list(DEFAULT_PARAMETERS)
CUSTOM_PARAMETERS[0] = 0.4
CUSTOM_PARAMETERS[2] = 3.1
CUSTOM_PARAMETERS[8] = 1.5
CUSTOM_PARAMETERS[11] = 1.9
CUSTOM_PARAMETERS[20] = 0.3


def case(name, reviews, **config):
    return {"name": name, "config": config, "reviews": reviews}


def on_time(*ratings):
    return [[int(r), 0] for r in ratings]


CASES = [
    case("good streak", on_time(G, G, G, G, G, G, G, G)),
    case("easy first", on_time(E, G, G, G)),
    case("hard streak", on_time(H, H, H, H, H, H)),
    case("mixed", on_time(E, G, H, A, G, G, E, G)),
    case("again from new", on_time(A, A, A, G, G, G, G)),
    case("repeated lapses", on_time(G, G, G, A, A, A, A, A, G, G, A, G)),
    case("relearning hard and easy", on_time(G, G, G, A, H, H, E, G)),
    case("very long intervals", on_time(*([E] * 6 + [G] * 14))),
    case("max interval cap", on_time(*([E] * 6 + [G] * 10)), maximum_interval=365),
    case(
        "late reviews",
        [[int(G), 0], [int(G), 0], [int(G), 72], [int(G), 24 * 30], [int(A), 24 * 400], [int(G), 0], [int(G), 24 * 5]],
    ),
    case(
        "early reviews",
        [[int(G), 0], [int(G), 0], [int(G), -24 * 2], [int(H), -20], [int(E), -12], [int(A), -6], [int(G), 0]],
    ),
    case("same-day review state", [[int(E), 0], [int(G), -24 * 3 + 1], [int(A), 0], [int(G), 0]]),
    case("retention 0.8", on_time(G, G, G, H, G, E), desired_retention=0.8),
    case("retention 0.97", on_time(G, G, G, H, G, E), desired_retention=0.97),
    case("no learning steps", on_time(A, H, G, A, G), learning_steps=[], relearning_steps=[]),
    case("one learning step", on_time(H, A, H, G, A, H, G), learning_steps=[300], relearning_steps=[600, 3600]),
    case("custom parameters", on_time(G, A, H, G, E, G, A, G), parameters=CUSTOM_PARAMETERS),
]


def run(spec):
    cfg = spec["config"]
    scheduler = Scheduler(
        parameters=cfg.get("parameters", DEFAULT_PARAMETERS),
        desired_retention=cfg.get("desired_retention", 0.9),
        learning_steps=[timedelta(seconds=s) for s in cfg.get("learning_steps", [60, 600])],
        relearning_steps=[timedelta(seconds=s) for s in cfg.get("relearning_steps", [600])],
        maximum_interval=cfg.get("maximum_interval", 36500),
        enable_fuzzing=False,
    )
    card = Card(card_id=1, due=START)
    steps = []
    for rating, delay_hours in spec["reviews"]:
        when = card.due + timedelta(hours=delay_hours)
        card, _ = scheduler.review_card(card, Rating(rating), when)
        steps.append(
            {
                "rating": rating,
                "review": when.isoformat(),
                "state": int(card.state),
                "step": card.step,
                "stability": card.stability,
                "difficulty": card.difficulty,
                "due": card.due.isoformat(),
                "retrievability_at_due": scheduler.get_card_retrievability(card, card.due),
            }
        )
    return {**spec, "start": START.isoformat(), "steps": steps}


print(json.dumps({"generator": f"py-fsrs {version('fsrs')}", "cases": [run(c) for c in CASES]}, indent=1))
