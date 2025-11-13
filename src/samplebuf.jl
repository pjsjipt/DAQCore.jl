using IntervalSets
using SampledSignals

import Unitful
import Unitful: Quantity
export DaqSampleBuf, samplerate, nchannels, nframes, domain
export ns, ms, µs, s, Hz, kHz, MHz, GHz, THz

export ClosedInterval, ..

"""
Represents a multi-channel regularly-sampled buffer that stores its own sample
rate (in samples/second). The wrapped data is an N-dimensional array. A 1-channel
sample can be represented with a 1D array or an Mx1 matrix, and a C-channel
buffer will be an MxC matrix. So a 1-second stereo audio buffer sampled at
44100Hz with 32-bit floating-point samples in the time domain would have the
type SampleBuf{Float32, 2}.
"""
struct DaqSampleBuf{T, N, D} <: AbstractSampleBuf{T, N}
    data::D
    samplerate::Float64
    DaqSampleBuf{T,N,D}(data::AbstractArray{T,N}, sr::Real) where {T,N,D} = new{T,N,D}(data,sr)
end
DaqSampleBuf(arr::D, sr::Real) where {T, N, D<:AbstractArray{T,N}} =
    DaqSampleBuf{T,N,D}(arr, sr)


DaqSampleBuf(T::Type, sr, dims...) = DaqSampleBuf(Array{T}(undef, dims...), sr)
DaqSampleBuf(T::Type, sr, len::Quantity) = DaqSampleBuf(T, sr, inframes(Int,len,sr))
DaqSampleBuf(T::Type, sr, len::Quantity, ch) =
    DaqSampleBuf(T, sr, inframes(Int,len,sr), ch)



# it's important to define Base.similar so that range-indexing returns the
# right type, instead of just a bare array
Base.similar(buf::DaqSampleBuf, ::Type{T}, dims::Dims) where {T} = DaqSampleBuf(Array{T}(undef, dims), samplerate(buf))
domain(buf::AbstractSampleBuf) = range(0.0, stop=(nframes(buf)-1)/samplerate(buf), length=nframes(buf))

# There's got to be a better way to define these functions, but the dispatch
# and broadcast behavior for AbstractArrays is complex and has subtle differences
# between Julia versions, so we basically just override functions here as they
# come up as problems
import Base: +, -, *, /
import Base.broadcast

const ArrayIsh = Union{Array, SubArray, LinRange, StepRangeLen}


# `find_buf` has borrowed from https://docs.julialang.org/en/latest/manual/interfaces/#Selecting-an-appropriate-output-array-1
find_buf(args::Tuple) = find_buf(find_buf(args[1]), Base.tail(args))
find_buf(x) = x

let btype = :DaqSampleBuf

    @eval find_buf(bc::Base.Broadcast.Broadcasted{Broadcast.ArrayStyle{$btype{T,N,D}}}) where {T,N,D} = find_buf(bc.args)
    @eval find_buf(::$btype, args::Tuple{$btype}) = args[1]
    @eval find_buf(::Any, args::Tuple{$btype}) = args[1]
    @eval find_buf(a::$btype, rest) = a
    
    @eval Base.BroadcastStyle(::Type{$btype{T,N,D}}) where {T,N,D} = Broadcast.ArrayStyle{$btype{T,N,D}}()
    @eval function Base.similar(bc::Broadcast.Broadcasted{Broadcast.ArrayStyle{$btype{T,N,D}}}, ::Type{ElType}) where {T,N,D,ElType}
        A = find_buf(bc)
        $btype(Array{ElType}(undef, length.(axes(bc))), samplerate(A))
    end
    
end

SampledSignals.typename(::DaqSampleBuf{T, N}) where {T, N} = "SampleBuf{$T, $N}"
SampledSignals.unitname(::DaqSampleBuf) = "s"
SampledSignals.srname(::DaqSampleBuf) = "Hz"


SampledSignals.toindex(buf::DaqSampleBuf, t::Number) = t
SampledSignals.toindex(buf::DaqSampleBuf, t::SampledSignals.FrameQuant) = inframes(Int, t) + 1
SampledSignals.toindex(buf::DaqSampleBuf, t::Unitful.Time) = inframes(Int, t, samplerate(buf)) + 1
SampledSignals.toindex(buf::DaqSampleBuf, t::Unitful.AbstractQuantity) = throw(Unitful.DimensionError(t, s))



