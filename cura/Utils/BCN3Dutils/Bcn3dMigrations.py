# Copyright (c) 2026 BCN3D Technologies
# Cura is released under the terms of the LGPLv3 or higher.

"""Migrations of user configuration files for BCN3D printers.

Runs on startup, before the container registry loads the user's machine stacks.
"""

import configparser
import glob
import os
from typing import Dict, List

from UM.Logger import Logger

# Stratos 2.4.0: Epsilon X50/X27 switched from Epsilon W hotends, profiles and G2 materials
# to the Omega family (Omega Hotend Tips, Omega profiles and materials). Stacks created with
# Stratos 2.3.x reference containers that no longer exist (e.g. variant
# "bcn3dw50g2_e3D_-_0.4mm_-_Brass", material "BCN3D_Filaments_PLA_G2_bcn3dx50_0.4mm",
# quality "bcn3dw50g2_global_Layer_0.20_mm_Quality"), which makes Stratos discard the printer.
_EPSILON_X_MACHINES = ("bcn3dx50", "bcn3dx27")
_OBSOLETE_PREFIXES = ("bcn3dw50g2_", "bcn3dw27g2_")
_OBSOLETE_MATERIAL_MARK = "_G2_"
_DEFAULT_VARIANT_FILE = "{machine}_e3D_-_0.4mm_-_RevoX"  # "Omega Hotend Tip 0.4 HR"

# Materials excluded on Epsilon X (keep in sync with "exclude_materials" in bcn3dx50/bcn3dx27.def.json).
# Their machine-specific containers for Epsilon X (e.g. "BCN3D_filaments_OmegaImpact_bcn3dx27_Omega_Hotend_Tip_0.4_HR")
# no longer exist, so stacks still using them (e.g. created with a 2.4.0 pre-release) must be reset too.
_EXCLUDED_MATERIALS = ("BCN3D_filaments_OmegaImpact", "BCN3D_Filaments_OmegaTooling", "BCN3D_filaments_OmegaCustom",
                       "BCN3D_filaments_OmegaResistantNylon", "BCN3D_filaments_OmegaProto", "polymaker_polysupport_175",
                       "polymaker_polycast_175", "basf_pc_abs_175", "SmartMaterials_asa_175")

# Container positions in a stack file ([containers] section).
_QUALITY_CHANGES, _INTENT, _QUALITY, _MATERIAL, _VARIANT, _DEFINITION = "1", "2", "3", "4", "5", "7"


def _isObsolete(container_id: str) -> bool:
    if container_id.startswith(_OBSOLETE_PREFIXES) or _OBSOLETE_MATERIAL_MARK in container_id:
        return True
    return any(container_id.startswith(material + "_" + machine + "_")
               for material in _EXCLUDED_MATERIALS for machine in _EPSILON_X_MACHINES)


def _machineOf(definition_id: str) -> str:
    for machine in _EPSILON_X_MACHINES:
        if definition_id == machine or definition_id.startswith(machine + "_extruder_"):
            return machine
    return ""


def _migrateStackFile(path: str) -> bool:
    parser = configparser.ConfigParser(interpolation = None)
    parser.read(path, encoding = "utf-8")
    if not parser.has_section("containers"):
        return False
    containers = parser["containers"]
    machine = _machineOf(containers.get(_DEFINITION, ""))
    if not machine:
        return False
    if not any(_isObsolete(containers.get(position, "")) for position in (_QUALITY, _MATERIAL, _VARIANT, _QUALITY_CHANGES)):
        return False  # Already migrated or created with the new definitions.

    is_extruder = parser.get("metadata", "type", fallback = "") == "extruder_train"
    changes = {  # type: Dict[str, str]
        _QUALITY_CHANGES: "empty_quality_changes",
        _INTENT: "empty_intent",
        _QUALITY: "empty_quality",
        _MATERIAL: "empty_material",
    }
    current_variant = containers.get(_VARIANT, "")
    if not is_extruder:
        changes[_VARIANT] = "empty_variant"
    elif _isObsolete(current_variant) or not current_variant.startswith(machine + "_e3D_"):
        changes[_VARIANT] = _DEFAULT_VARIANT_FILE.format(machine = machine)
    for position, new_id in changes.items():
        if position in containers:
            containers[position] = new_id

    with open(path, "w", encoding = "utf-8") as f:
        parser.write(f)
    return True


def migrateEpsilonXStacks(data_storage_path: str) -> List[str]:
    """Reset Epsilon X50/X27 stacks created with Stratos <= 2.3 to Omega hotends.

    Material and quality are emptied so Stratos selects the machine defaults on load.
    Returns the list of migrated files. Safe to call on every start (idempotent).
    """
    migrated = []  # type: List[str]
    patterns = [os.path.join(data_storage_path, "machine_instances", "*.global.cfg"),
                os.path.join(data_storage_path, "extruders", "*.extruder.cfg")]
    for pattern in patterns:
        for path in glob.glob(pattern):
            try:
                if _migrateStackFile(path):
                    migrated.append(path)
            except Exception:
                Logger.logException("w", "Could not migrate BCN3D stack file %s", path)
    for path in migrated:
        Logger.log("i", "Migrated Epsilon X stack to Omega hotends: %s", path)
    return migrated
