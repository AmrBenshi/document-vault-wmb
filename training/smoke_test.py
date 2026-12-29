"""Verify the bundled INT8 classifier without retraining or modifying assets."""
import json
import re
from pathlib import Path

import numpy as np
from ai_edge_litert.interpreter import Interpreter

assets = Path(__file__).resolve().parents[1] / "assets"
metadata = json.loads((assets / "topics.json").read_text())
words, labels = metadata["words"], metadata["labels"]
interpreter = Interpreter(model_path=str(assets / "topics.tflite"))
interpreter.allocate_tensors()
input_spec = interpreter.get_input_details()[0]
output_spec = interpreter.get_output_details()[0]
assert input_spec["dtype"] == np.int8 and output_spec["dtype"] == np.int8
assert list(input_spec["shape"]) == [1, len(words)]
assert list(output_spec["shape"]) == [1, len(labels)]
print("Input:", input_spec["shape"], input_spec["dtype"], input_spec["quantization"])
print("Output:", output_spec["shape"], output_spec["dtype"], output_spec["quantization"])
cases = [
    ("deep neural learning", "Computer Science"),
    ("clinical health patients", "Medicine"),
    ("quantum energy", "Physics"),
    ("trade markets", "Economics"),
    ("dna cell", "Biology"),
    ("algebra proof", "Mathematics"),
    ("qzxj", None),
]
for sentence, expected in cases:
    tokens = set(re.findall(r"[a-z]+", sentence.lower()))
    features = np.array([[int(word in tokens) for word in words]], dtype=np.int8)
    interpreter.set_tensor(input_spec["index"], features)
    interpreter.invoke()
    scores = interpreter.get_tensor(output_spec["index"])[0]
    maximum = scores.max()
    matches = np.flatnonzero(scores == maximum)
    actual = labels[matches[0]] if maximum > 0 and len(matches) == 1 else None
    print(f"{sentence}: {actual} {scores.tolist()}")
    assert actual == expected, (sentence, expected, actual)
print(f"{len(cases)}/{len(cases)} smoke cases passed.")
