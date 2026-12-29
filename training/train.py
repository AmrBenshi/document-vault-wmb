"""Run from the project root with numpy, tflite, flatbuffers and ai-edge-litert."""

import json
import re
import runpy
from pathlib import Path

import flatbuffers
import numpy as np
import tflite as t

# Small author-written training corpus. Each sentence is one example.
examples = {
    "Computer Science": "Machine learning trains neural networks on data. Computer vision algorithms recognize images using deep learning. Software engineering uses algorithms and programming languages. Database systems manage data and network security. Artificial intelligence models classify text with neural networks. Cloud computing supports distributed computer systems.",
    "Medicine": "Clinical trials evaluate drug treatment for patients. Medical research studies cancer and disease prevention. Patient health depends on diagnosis and therapy. Hospital patients receive treatment for heart disease. Clinical medicine studies symptoms and infection. Blood pressure predicts cardiovascular risk.",
    "Physics": "Quantum mechanics explains particle energy and motion. Physics studies light waves and magnetic fields. Electron interactions change atomic energy levels. Gravity and force affect mass and velocity. Quantum particles exhibit wave properties. Electric fields influence charged particles.",
    "Economics": "Economic growth depends on trade and investment. Inflation affects market prices and interest rates. Financial markets influence banking and investment. Economics studies supply demand and income. Monetary policy affects employment and inflation. International trade influences economic development.",
    "Biology": "Cell division requires DNA replication. Biology studies species and evolution. Gene expression regulates protein production. Plants and animals form ecosystems. Genetic variation influences natural selection. Molecular biology examines cells and proteins.",
    "Mathematics": "Algebra studies equations and polynomials. Mathematical proof uses logic and induction. Calculus studies derivatives and integrals. Linear algebra uses matrices and vectors. Probability theory examines random variables. Geometry studies angles and triangles.",
}
stop_words = set("and the on in for of with using uses studies".split())


def tokens(text):
    return set(re.findall("[a-z]+", text.lower())) - stop_words


vocabulary = sorted(set.union(*(tokens(x) for x in examples.values())))


def features(text):
    present = tokens(text)
    return np.array([word in present for word in vocabulary], np.int8)


# Nearest-centroid linear scores on binary word vectors.
weights = np.stack(
    [sum(features(s) for s in x.split(".") if s.strip()) for x in examples.values()]
)
weights = np.rint(
    100.0 * weights / np.linalg.norm(weights, axis=1, keepdims=True)
).astype(np.int8)
builder = flatbuffers.Builder(4096)


def build_table(name, **fields):
    getattr(t, name + "Start")(builder)
    for k, val in fields.items():
        getattr(t, name + "Add" + k)(builder, val)
    return getattr(t, name + "End")(builder)


def int_vector(*xs):
    return builder.CreateNumpyVector(np.array(xs, np.int32))


def offset_vector(*xs):
    builder.StartVector(4, len(xs), 4)
    for x in reversed(xs):
        builder.PrependUOffsetTRelative(x)
    return builder.EndVector()


def tensor(name, shape, buffer_index, scale):
    quantization = build_table(
        "QuantizationParameters",
        Scale=builder.CreateNumpyVector(np.array([scale], np.float32)),
        ZeroPoint=builder.CreateNumpyVector(np.array([0], np.int64)),
    )
    return build_table(
        "Tensor",
        Name=builder.CreateString(name),
        Shape=int_vector(*shape),
        Type=t.TensorType.INT8,
        Buffer=buffer_index,
        Quantization=quantization,
    )


tensors = offset_vector(
    tensor("words", [1, len(vocabulary)], 0, 1),
    tensor("centroids", weights.shape, 1, 0.01),
    tensor("scores", [1, len(examples)], 0, 0.04),
)
classifier = build_table(
    "Operator",
    Inputs=int_vector(0, 1, -1),
    Outputs=int_vector(2),
    BuiltinOptionsType=t.BuiltinOptions.FullyConnectedOptions,
    BuiltinOptions=build_table("FullyConnectedOptions"),
)
graph = build_table(
    "SubGraph",
    Tensors=tensors,
    Inputs=int_vector(0),
    Outputs=int_vector(2),
    Operators=offset_vector(classifier),
    Name=builder.CreateString("classifier"),
)
code = build_table("OperatorCode", BuiltinCode=9, DeprecatedBuiltinCode=9, Version=4)
model = build_table(
    "Model",
    Version=3,
    OperatorCodes=offset_vector(code),
    Subgraphs=offset_vector(graph),
    Buffers=offset_vector(
        build_table("Buffer"),
        build_table("Buffer", Data=builder.CreateByteVector(weights.tobytes())),
    ),
)
builder.Finish(model, b"TFL3")
assets = Path("assets")
(assets / "topics.tflite").write_bytes(builder.Output())
(assets / "topics.json").write_text(
    json.dumps(dict(words=vocabulary, labels=list(examples))), encoding="utf-8"
)

# Run the same checks used for the shipped model.
runpy.run_path(str(Path(__file__).with_name("smoke_test.py")))
