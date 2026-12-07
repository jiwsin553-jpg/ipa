"""Export arunapb/NutriConsistNet V2 (CC BY 4.0) to an offline iOS model.

Usage: python convert-plate-model.py CHECKPOINT OUTPUT.mlmodel [validation.onnx]
Requires torch, numpy, coremltools and onnx. Checkpoint revision and hash below.
The optional ONNX graph uses the same rounded weights for desktop validation.
"""
import hashlib
import sys
from pathlib import Path

import numpy as np
import onnx
from coremltools.proto import Model_pb2, FeatureTypes_pb2
from onnx import TensorProto, helper, numpy_helper

path, destination = map(Path, sys.argv[1:3])
assert hashlib.sha256(path.read_bytes()).hexdigest() == "a2e35b7e76516c36b3e69446aa0295180406b96a58b9f91eaf3270d135536a9b"
import torch
weights = {key: value.numpy() for key, value in torch.load(path, map_location="cpu", weights_only=True).items()}
spec = Model_pb2.Model()
spec.specificationVersion = 4
meta = spec.description.metadata
meta.author = "arunapb / NutriConsistNet V2; Core ML adaptation by Kal IA"
meta.license = "CC BY 4.0 https://creativecommons.org/licenses/by/4.0/"
meta.shortDescription = "https://huggingface.co/arunapb/nutriconsistnet/tree/2a3d367ebc22df93d077c3833a7c92bdf16d6614"
image = spec.description.input.add()
image.name = "photo"
image.type.imageType.width = image.type.imageType.height = 320
image.type.imageType.colorSpace = FeatureTypes_pb2.ImageFeatureType.RGB
net = spec.neuralNetwork
nodes, constants = [], []

def add_layer(name, inputs):
    layer = net.layers.add()
    layer.name = name
    layer.input.extend(inputs)
    layer.output.append(name)
    return layer

def constant(name, array):
    constants.append(numpy_helper.from_array(np.asarray(array, dtype=np.float32), name))
    return name

def padding(layer, n):
    for _ in range(2):
        edge = layer.valid.paddingAmounts.borderAmounts.add()
        edge.startEdgeSize = edge.endEdgeSize = n

def conv_bn(source, name, bn, stride=1):
    w = weights[name + ".weight"]
    scale = weights[bn + ".weight"] / np.sqrt(weights[bn + ".running_var"] + 1e-5)
    bias = weights[bn + ".bias"] - weights[bn + ".running_mean"] * scale
    w = (w * scale[:, None, None, None]).astype("<f2")
    bias = bias.astype("<f2")
    layer = add_layer(name, [source]).convolution
    layer.outputChannels, layer.kernelChannels = w.shape[:2]
    layer.kernelSize.extend(w.shape[2:])
    layer.stride.extend([stride]*2)
    pad = w.shape[2]//2
    padding(layer, pad)
    layer.weights.float16Value = w.tobytes()
    layer.hasBias = True
    layer.bias.float16Value = bias.tobytes()
    nodes.append(helper.make_node("Conv", [source, constant(name+"W", w), constant(name+"B", bias)], [name], pads=[pad]*4, strides=[stride]*2))
    return name

def relu(source):
    name = source + "_relu"
    add_layer(name, [source]).activation.ReLU.SetInParent()
    nodes.append(helper.make_node("Relu", [source], [name]))
    return name

def linear(source, name):
    w, b = (weights[name+"."+key].astype("<f2") for key in ("weight","bias"))
    layer = add_layer(name, [source]).innerProduct
    layer.outputChannels, layer.inputChannels = w.shape
    layer.weights.float16Value = w.tobytes()
    layer.hasBias = True
    layer.bias.float16Value = b.tobytes()
    nodes.append(helper.make_node("Gemm", [source,constant(name+"W", w),constant(name+"B", b)], [name],transB=1))
    return name

std = np.array([.229,.224,.225])
mean = np.array([.485,.456,.406])
norm = add_layer("normalized", ["photo"]).scale
norm.shapeScale.extend([3,1,1])
norm.scale.floatValue.extend(1/(255*std))
norm.hasBias = True
norm.shapeBias.extend([3,1,1])
norm.bias.floatValue.extend(-mean/std)
nodes.append(helper.make_node("Mul",["photo",constant("scale", (1/(255*std)).reshape(3,1,1))],["scaled"]))
nodes.append(helper.make_node("Add",["scaled",constant("bias",(-mean/std).reshape(3,1,1))],["normalized"]))
x = relu(conv_bn("normalized","backbone.conv1","backbone.bn1",2))
pool = add_layer("pool", [x]).pooling
pool.kernelSize.extend([3,3])
pool.stride.extend([2,2])
padding(pool, 1)
nodes.append(helper.make_node("MaxPool",[x],["pool"],kernel_shape=[3,3],strides=[2,2],pads=[1]*4))
x = "pool"
for stage, blocks in enumerate([3,4,6,3], 1):
    for block in range(blocks):
        prefix = f"backbone.layer{stage}.{block}."
        stride = 2 if stage > 1 and block == 0 else 1
        skip = conv_bn(x,prefix+"downsample.0",prefix+"downsample.1",stride) if block==0 else x
        for i in (1,2,3):
            x = conv_bn(x,prefix+f"conv{i}",prefix+f"bn{i}",stride if i==2 else 1)
            if i<3: x=relu(x)
        name = prefix+"residual"
        add_layer(name,[x,skip]).add.SetInParent()
        nodes.append(helper.make_node("Add",[x,skip],[name]))
        x=relu(name)
pool=add_layer("pooled",[x]).pooling
pool.type=1  # AVERAGE
pool.globalPooling=True
pool.valid.SetInParent()
nodes.append(helper.make_node("GlobalAveragePool",[x],["pooled4d"]))
nodes.append(helper.make_node("Flatten",["pooled4d"],["pooled"]))
x=relu(linear("pooled","trunk.0"))
outputs=[]
for name, size in (("mass_head",1),("density_head",4)):
    source=linear(x,name)
    out=spec.description.output.add()
    out.name=source
    out.type.multiArrayType.shape.extend([size])
    out.type.multiArrayType.dataType=FeatureTypes_pb2.ArrayFeatureType.FLOAT32
    outputs.append(helper.make_tensor_value_info(source,TensorProto.FLOAT,[1,size]))
destination.write_bytes(spec.SerializeToString())
if len(sys.argv)>3:
    graph=helper.make_graph(nodes,"plate",[helper.make_tensor_value_info("photo",TensorProto.FLOAT,[1,3,320,320])],outputs,constants)
    model=helper.make_model(graph,opset_imports=[helper.make_opsetid("",13)])
    model.ir_version=8
    onnx.save(model,sys.argv[3])
