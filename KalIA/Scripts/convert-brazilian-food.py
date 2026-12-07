"""Export aitalo/convnext-tiny-comida-brasileira (Apache-2.0) for offline region classification.
Conversion: torch 2.7, transformers 4.52, coremltools 8.3. Supply a local snapshot
of revision 4dd99182f15ce2969ed369cd42fa877426829847 and the output .mlmodel path.
"""
import sys
from pathlib import Path

import coremltools as ct
import numpy as np
import torch
from transformers import ConvNextForImageClassification


class RegionClassifier(torch.nn.Module):
    def __init__(self, source):
        super().__init__()
        self.model = ConvNextForImageClassification.from_pretrained(source, local_files_only=True)
        self.register_buffer("mean", torch.tensor([.485, .456, .406]).view(1, 3, 1, 1))
        self.register_buffer("std", torch.tensor([.229, .224, .225]).view(1, 3, 1, 1))

    def forward(self, image):
        return self.model((image / 255 - self.mean) / self.std).logits.softmax(dim=-1)


if __name__ == "__main__":
    torch.set_num_threads(4)
    wrapper = RegionClassifier(sys.argv[1]).eval()
    example = torch.ones(1, 3, 224, 224)
    traced = torch.jit.trace(wrapper, example)
    model = ct.convert(traced, convert_to="neuralnetwork",
                       inputs=[ct.ImageType(name="region", shape=example.shape)],
                       outputs=[ct.TensorType(name="probabilities")])
    from coremltools.models.neural_network.quantization_utils import quantize_weights
    model = quantize_weights(model, nbits=16)
    model.author = "aitalo; Core ML adaptation by Kal IA"
    model.license = "Apache-2.0"
    model.save(sys.argv[2])
