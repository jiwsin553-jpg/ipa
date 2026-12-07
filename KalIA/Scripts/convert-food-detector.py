"""Convert FoodSeg103 YOLO detection heads to a native Core ML neural network.

Source weights and training model: https://huggingface.co/magnusdtd/yolov8-foodseg103
Pin cd5730d1f55638b304a9ec249931301e069d3f88. Requires onnx, numpy, coremltools.
"""
import hashlib
import sys
from pathlib import Path

import numpy as np
import onnx
from coremltools.proto import Model_pb2, FeatureTypes_pb2

source, destination = map(Path, sys.argv[1:])
assert hashlib.sha256(source.read_bytes()).hexdigest() == "d81ba2e44c45cead8c20581f2185928fa1a33fbf0e8643fbce4bdf476df201c5"
graph = onnx.load(source).graph
weights = {v.name: onnx.numpy_helper.to_array(v) for v in graph.initializer}
model = Model_pb2.Model()
model.specificationVersion = 4
model.description.metadata.author = "magnusdtd / Ultralytics"
model.description.metadata.license = "Source model metadata: AGPL-3.0"
image = model.description.input.add()
image.name = graph.input[0].name
image.type.imageType.width = image.type.imageType.height = 768
image.type.imageType.colorSpace = FeatureTypes_pb2.ImageFeatureType.RGB
net = model.neuralNetwork
norm = net.preprocessing.add()
norm.featureName = image.name
norm.scaler.channelScale = 1 / 255
aliases = {}
for level, size in enumerate([96, 48, 24]):
    for head, channels, name in [(2, 64, "boxes"), (3, 104, "classes"), (4, 32, "coefficients")]:
        node_name = f"/model.22/cv{head}.{level}/cv{head}.{level}.2/Conv"
        original = next(n.output[0] for n in graph.node if n.name == node_name)
        aliases[original] = f"{name}{level}"
        output = model.description.output.add()
        output.name = aliases[original]
        output.type.multiArrayType.shape.extend([channels, size, size])
        output.type.multiArrayType.dataType = FeatureTypes_pb2.ArrayFeatureType.FLOAT32

aliases["output1"] = "prototypes"
output = model.description.output.add()
output.name = "prototypes"
output.type.multiArrayType.shape.extend([32, 192, 192])
output.type.multiArrayType.dataType = FeatureTypes_pb2.ArrayFeatureType.FLOAT32

required = set(aliases)
nodes = []
for node in reversed(graph.node):
    if required.intersection(node.output):
        nodes.append(node)
        required.update(node.input)

def padding(layer, values):
    for start, end in zip(values[:2], values[2:]):
        border = layer.valid.paddingAmounts.borderAmounts.add()
        border.startEdgeSize, border.endEdgeSize = start, end

for node in reversed(nodes):
    layer = net.layers.add()
    layer.name = node.name
    layer.input.extend(aliases.get(k, k) for k in node.input if k and k not in weights)
    layer.output.extend(aliases.get(k, k) for k in node.output)
    attr = {a.name: onnx.helper.get_attribute_value(a) for a in node.attribute}
    op = node.op_type
    if op in ("Conv", "ConvTranspose"):
        conv = layer.convolution
        w = weights[node.input[1]]
        conv.isDeconvolution = op == "ConvTranspose"
        if conv.isDeconvolution:
            assert attr["group"] == 1 and not any(attr.get("output_padding", []))
            conv.kernelChannels, conv.outputChannels = w.shape[:2]
        else:
            conv.outputChannels, conv.kernelChannels = w.shape[:2]
        conv.kernelSize.extend(w.shape[2:])
        conv.stride.extend(attr["strides"])
        conv.dilationFactor.extend(attr["dilations"])
        conv.nGroups = attr["group"]
        conv.weights.float16Value = w.astype("<f2").tobytes()
        conv.hasBias = True
        conv.bias.float16Value = weights[node.input[2]].astype("<f2").tobytes()
        padding(conv, attr["pads"])
    elif op == "MaxPool":
        layer.pooling.kernelSize.extend(attr["kernel_shape"])
        layer.pooling.stride.extend(attr["strides"])
        padding(layer.pooling, attr["pads"])
    elif op == "Sigmoid":
        layer.activation.sigmoid.SetInParent()
    elif op == "Split":
        assert attr["axis"] == 1 and len(set(attr["split"])) == 1
        layer.split.nOutputs = len(node.output)
    elif op == "Concat":
        assert attr["axis"] == 1
        layer.concat.SetInParent()
    elif op == "Resize":
        assert attr["mode"] == b"nearest" and np.array_equal(weights[node.input[2]], [1, 1, 2, 2])
        layer.upsample.scalingFactor.extend([2, 2])
    elif op == "Mul":
        layer.multiply.SetInParent()
    elif op == "Add":
        layer.add.SetInParent()
    else:
        raise ValueError(op)
destination.parent.mkdir(parents=True, exist_ok=True)
destination.write_bytes(model.SerializeToString())
