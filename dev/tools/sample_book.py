"""The long sample book: Dune's title and author, over text written for KandleOS. Not a word of it is the novel's: the
tests need a book of this length, and the drawings and screenshots need a page to show. The page they show is
PAGE of chapter 58, the one in design/lib/kandle.py. That page, the first lines and a few chapter names borrow their
shape, not their words, from Moby-Dick (public domain), which this book replaced in the tests."""
import random, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "design/lib"))
from kandle import PAGE  # noqa: E402

CHAPTERS = 135
NOTE = "Sample text written for KandleOS. It is not the text of the novel."

# Chapters with a name that something looks for. The rest are made of the lists below.
NAMED = {1: "First Light", 10: "Stilgar at the Door", 51: "The Night Wind", 52: "The Hawk", 53: "A Meeting",
         54: "The Smuggler’s Story", 55: "Of the Unreliable Maps of the Desert",
         56: "Of the Less Unreliable Maps of the Desert, and the True Accounts of Its Crossings",
         57: "Of Sand in Boots; in Bread; in Engines; in Clocks; in Letters; in Mountains; in Stars",
         58: "Shade", 59: "Footprints", 60: "The Rope", 73: "The Last Rock before the Open Sand",
         110: "Stilgar Counts the Water", 135: "The Long Way Home"}
FIRST = ("The Dry", "The Second", "A Borrowed", "The Quiet", "The Broken", "An Honest", "The Lower", "A Narrow", "The Old", "The Last")
SECOND = ("Well", "Lamp", "Ridge", "Bargain", "Compass", "Stair", "Season", "Door", "Watch", "Crossing", "Letter", "Kettle", "Storm")

WHO = ("the guide", "the older woman", "the boy with the lamp", "the keeper of the well", "the smuggler", "my brother",
       "the man from the coast", "the weather clerk", "the girl who drew the maps", "the cook")
THING = ("a coil of rope", "the last of the bread", "a brass compass", "two empty jars", "a folded map", "the small lamp",
         "a bundle of letters", "the spare filter", "a pair of mended boots", "the ledger of the wells")
PLACE = ("the lower stair", "the north ridge", "the long gallery", "the dry well", "the foot of the cliff", "the salt flat",
         "the second marker", "the mouth of the canyon", "the old landing field", "the watch room")
WHEN = ("Before dawn", "Toward evening", "On the third day", "When the wind dropped", "After the storm", "In the cool of the night",
        "At noon", "While the others slept", "A week later", "By the time the moon was up")
QUALITY = ("patient", "careful", "stubborn", "silent", "exact", "generous", "watchful", "tired", "cheerful", "unhurried")

SENTENCES = (
    "{when} we came to {place}, and {who} set down {thing} without a word.",
    "{Who} had been {quality} all morning, which is a thing the desert teaches quickly or not at all.",
    "There was nothing at {place} except the wind and what the wind had forgotten to take.",
    "Nobody asked where {thing} had come from, because in that country a question is a kind of debt.",
    "I have read that sand is only stone which has stopped arguing, and at {place} I believed it.",
    "{when}, {who} counted the water twice, wrote the number down, and closed the book.",
    "The caravan went by at a distance, so slowly that it seemed to be the horizon that moved.",
    "It is easy to be {quality} with a full jar; the difficulty begins somewhere after the half.",
    "{Who} said that every road in the desert is a promise, and that most of them are kept by nobody.",
    "We tied {thing} to the marker, so that whoever came after us would know that we had not been careless.",
    "From {place} one could see the whole of the basin, brown and gold and perfectly indifferent.",
    "The heat came up through the soles of our boots and stayed there like an uninvited guest.",
    "Then the sand began to speak, first in a whisper and then in a long low note that nobody could place.",
    "{Who} laughed at this, and shared out the dates, and we were all a little ashamed of having been afraid.",
    "I kept {thing} for years afterwards, although I could never explain to anyone what it was for.",
    "Whoever built the rooms behind {place} had understood that coolness is a kind of wealth.",
    "{when} the stars were so many and so near that {who} complained of the noise.",
    "A track is a sentence written by the feet, and the wind is a very strict editor.",
    "We were {quality} travelers by then, and did not speak of supper until it was in front of us.",
    "The instruments disagreed, as instruments do, and {who} decided the matter by looking at the sky.",
    "On the far side of {place} the ground was hard and ringing, and we walked faster without meaning to.",
    "Three times that night I heard steps outside, and three times it was only the cloth moving on its poles.",
    "{Who} mended {thing} by the light of the small stove, humming the same four notes over and over.",
    "Every well has its keeper, and every keeper has a story about the one well that was better than his.",
    "It rained once in that place, they said, and the children had run indoors to ask what was falling.",
    "The shadow of the ridge crossed the camp at the same minute each day, and we set our clocks by it.",
    "I asked how far it was to {place}, and was told that it depended on how much I was carrying.",
    "Behind us the dunes closed over the path as quietly as a hand is laid upon a book.")
SAID = ("“You will want shade before you want water,” said {who}, “and you will want company before either.”",
        "“That is not the way.” {Who} pointed up the slope. “That is only where the last people went wrong.”",
        "“Is it far?” I asked. “It was yesterday,” said {who}.",
        "“Sleep now,” said {who}. “The sand will still be there in the morning.”",
        "“Nobody owns the wind,” said {who}, “but there are people here who will sell it to you.”",
        "“How do you know the place?” “By the silence,” said {who}, and would not explain.")
STILGAR = ("Stilgar stood at the entrance and let us pass one by one, and I think he counted our breaths.",
           "“Water first,” said Stilgar, “and then the news.”",
           "I had not seen Stilgar smile before, and I am not certain that I saw it then.",
           "Stilgar walked ahead, and where he had stepped there was hardly a mark to follow.",
           "It was Stilgar who heard it first; he raised one hand, and forty people became stones.")
OPENING = ("Call it Arrakis. Some years ago, never mind how many, having little water and nothing in particular to keep me among "
           "the green places, I thought I would walk about a little and see the dry part of the world.")


def title(n):
    return NAMED.get(n) or f"{FIRST[n * 7 % len(FIRST)]} {SECOND[n * 5 % len(SECOND)]}"


def chapter(n):
    """The paragraphs of one chapter, the same at every run."""
    pick = random.Random(n)

    def fill(pattern):
        words = {"who": pick.choice(WHO), "thing": pick.choice(THING), "place": pick.choice(PLACE), "when": pick.choice(WHEN),
                 "quality": pick.choice(QUALITY)}
        s = pattern.format(Who=words["who"][0].upper() + words["who"][1:], **words)
        return s[0].upper() + s[1:]

    out = []
    for _ in range(pick.randint(16, 24)):
        if pick.random() < 0.22:
            out.append(fill(pick.choice(SAID)))
        else:
            out.append(" ".join(fill(s) for s in pick.sample(SENTENCES, pick.randint(3, 6))))
    if n % 4 == 2 or "Stilgar" in title(n):
        for at in pick.sample(range(len(out)), 3):
            out.insert(at, pick.choice(STILGAR))
    if n == 1:
        out.insert(0, OPENING)
    if n == 58:
        # The four lines before it put its last paragraph whole on one page, on both screens the scenarios run on.
        out[6:6] = ["We had come over the second ridge by then, and the guide let us sit down. Nobody spoke of the way we had "
                    "still to go. We looked back instead, at the way we had come, and could not find it.", *PAGE]
    return out


# Two books about work, for a Library that is not all novels. Ours too: short sentences in any order.
SUBJECTS = {
    "kubernetes": (("What a Cluster Is", "Containers First", "Pods", "Deployments", "Services", "Storage", "Rolling Updates",
                    "When a Node Fails", "Who May Do What", "Watching It Run"), (
        "A cluster is a number of machines that agree to be treated as one.",
        "You write down what should be running, and the cluster keeps comparing that with what is.",
        "A pod is the smallest thing you can ask for: one container, or a few that belong together.",
        "Nobody repairs a pod. It is thrown away, and another takes its place.",
        "The address of a pod changes each time, so nothing should remember it.",
        "A service is a name that stays, in front of pods that do not.",
        "Ask for three copies, stop one of them, and count again after a few seconds.",
        "An update replaces the copies one at a time, and waits for each to say that it is ready.",
        "If the new version never becomes ready, the old one is still there and still answering.",
        "Keep the files that describe the cluster in version control, and change nothing by hand.",
        "Set a limit for memory before the first busy day sets it for you.",
        "What has to outlive a container belongs on a volume.",
        "Give each program the few rights it needs, and look at the list again every season.",
        "Read the events first and the logs second; the answer is often in the first line.")),
    "hamming": (("Orientation", "On Asking", "Numbers with Names", "Codes that Mend Themselves", "Simulation", "Filters",
                 "Measuring the Wrong Thing", "Experts", "Style in Work", "You and the Next Ten Years"), (
        "Half of an engineer’s knowledge is out of date before the career is half over, so learn how to learn.",
        "A good question is worth a week, and most weeks are spent without one.",
        "Before you compute, say roughly what the answer will be, and find out later why you were wrong.",
        "What you can measure easily is seldom what you wanted to know.",
        "Three check digits, well placed, can point at the one digit that went wrong.",
        "The machine will do exactly as it is told, which is the whole of the difficulty.",
        "An expert knows why it cannot be done, and is right until the day that someone does it.",
        "Leave the door of the office open: the interruptions are where the problems come from.",
        "A simulation answers the question you gave it, not the one you meant.",
        "If the result looks too good, look at the instrument.",
        "Work on what matters, or at least be able to say why you do not.",
        "Small steps in one direction go further than large ones in every direction.",
        "Write it so that someone tired can follow it.",
        "Luck comes to those who have already thought about the problem.")),
}


def subject(book):
    """[(chapter's name, paragraphs)] of one of SUBJECTS, the same at every run."""
    names, sentences = SUBJECTS[book]
    out = []
    for n, name in enumerate(names):
        pick = random.Random(f"{book} {n}")
        out.append((name, [" ".join(pick.sample(sentences, pick.randint(3, 5))) for _ in range(18)]))
    return out
