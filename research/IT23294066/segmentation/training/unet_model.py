"""The U-Net baselines: `resnet34` (ImageNet-pretrained encoder, segmentation_models_pytorch) and `plain`
(Ronneberger et al. 2015, with padded convolutions and batch normalisation, from scratch). Both return one logit per pixel.
Plan: experiments/2026-12-20_unet_baseline.md."""
import torch
from torch import nn
from torch.nn import functional as F

ARCHS = ("resnet34", "plain")


def _double_conv(n_in, n_out):
    layers = []
    for a, b in ((n_in, n_out), (n_out, n_out)):
        layers += [nn.Conv2d(a, b, 3, padding=1, bias=False), nn.BatchNorm2d(b), nn.ReLU(inplace=True)]
    return nn.Sequential(*layers)


class PlainUNet(nn.Module):
    def __init__(self, base=64):
        super().__init__()
        c = [base * 2 ** k for k in range(5)]
        self.down = nn.ModuleList([_double_conv(3 if k == 0 else c[k - 1], c[k]) for k in range(5)])
        self.up = nn.ModuleList([nn.ConvTranspose2d(c[k], c[k - 1], 2, stride=2) for k in (4, 3, 2, 1)])
        self.merge = nn.ModuleList([_double_conv(c[k], c[k - 1]) for k in (4, 3, 2, 1)])
        self.head = nn.Conv2d(base, 1, 1)

    def forward(self, x):
        skips = []
        for k, block in enumerate(self.down):
            x = block(x if k == 0 else F.max_pool2d(x, 2))
            skips.append(x)
        for k, (up, merge) in enumerate(zip(self.up, self.merge)):
            x = merge(torch.cat([skips[3 - k], up(x)], dim=1))
        return self.head(x)


def build_model(arch, pretrained=True, base=64):
    """pretrained only matters for resnet34; pass False when a checkpoint is loaded afterwards."""
    if arch == "plain":
        return PlainUNet(base)
    if arch == "resnet34":
        import segmentation_models_pytorch as smp       # only in the U-Net environment, not needed for the plain model
        return smp.Unet("resnet34", encoder_weights="imagenet" if pretrained else None, classes=1)
    raise ValueError(f"unknown architecture {arch!r}, choose from {ARCHS}")
