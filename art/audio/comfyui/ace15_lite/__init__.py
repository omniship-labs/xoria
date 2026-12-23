"""ACE-Step 1.5 text encoder without its 1.7B language model.

The stock DualCLIPLoader (type "ace") always loads both Qwen files, about
4.7 GB, even when TextEncodeAceStepAudio1.5 has generate_audio_codes off.
With the codes off only the 0.6B encoder is used, so this loader loads that
file alone (about 1.2 GB). Keep generate_audio_codes off with it.
"""
import folder_paths
import comfy.sd
import comfy.utils
import comfy.text_encoders.ace15 as ace15


class _ACE15NoLM(ace15.ACE15TEModel):
    def __init__(self, device="cpu", dtype=None, model_options={}):
        super().__init__(device=device, dtype=dtype, dtype_llama=dtype, lm_model=None, model_options=model_options)
        self.lm_model = "_no_lm"  # getattr-safe name that never exists

    def encode_token_weights(self, token_weight_pairs):
        if token_weight_pairs["lm_metadata"]["generate_audio_codes"]:
            raise ValueError("ACE15 lite encoder has no language model: set generate_audio_codes off")
        return super().encode_token_weights(token_weight_pairs)

    def get_dynamic_vram__units(self):
        return ([], [])


class ACE15LiteTextEncoderLoader:
    @classmethod
    def INPUT_TYPES(cls):
        return {"required": {"clip_name": (folder_paths.get_filename_list("text_encoders"),)}}

    RETURN_TYPES = ("CLIP",)
    FUNCTION = "load"
    CATEGORY = "loaders/ace"

    def load(self, clip_name):
        path = folder_paths.get_full_path_or_raise("text_encoders", clip_name)
        sd = comfy.utils.load_torch_file(path, safe_load=True)

        class Target:
            pass
        t = Target()
        t.params = {}
        t.clip = _ACE15NoLM
        t.tokenizer = ace15.ACE15Tokenizer
        clip = comfy.sd.CLIP(t, parameters=comfy.utils.calculate_parameters(sd), state_dict=[sd])
        return (clip,)


NODE_CLASS_MAPPINGS = {"ACE15LiteTextEncoderLoader": ACE15LiteTextEncoderLoader}
NODE_DISPLAY_NAME_MAPPINGS = {"ACE15LiteTextEncoderLoader": "ACE-Step 1.5 text encoder (no LM, low memory)"}
