#include "cuda_runtime.h"
#include "device_launch_parameters.h"

#include "RtWeekend.h"

#include "Camera.h"
#include "Hittable.h"
#include "HittableList.h"
#include "Material.h"
#include "Sphere.h"

#include "Ray.h"
#include "Color.h"
#include "Vec3.h"

#include <stdio.h>
#include <iostream>
#include <cstdlib>
#include <fstream>
#include <curand_kernel.h>

inline void checkCuda(cudaError_t result, const char* func, const char* file,
	int line)
{
	if (result != cudaSuccess)
	{
		std::cerr << "CUDA error = " << static_cast<unsigned int>(result)
			<< " (" << cudaGetErrorString(result) << ") at "
			<< file << ":" << line << " '" << func << "'\n";
		cudaDeviceReset();
		std::exit(99);
	}
}

#define checkCudaErrors(val) checkCuda((val), #val, __FILE__, __LINE__);

__global__ void renderInit(int maxX, int maxY, curandState* randState)
{
	int i = threadIdx.x + blockIdx.x * blockDim.x;
	int j = threadIdx.y + blockIdx.y * blockDim.y;
	if (i >= maxX || j >= maxY) return;

	int pixelIndex = j * maxX + i;
	curand_init(
		1984,
		pixelIndex,
		0,
		&randState[pixelIndex]
	);
}
__device__ Color RayColor(Ray r, Hittable** world, curandState* localRandState)
{
	Color attenuation(1.0, 1.0, 1.0);

	for (int bounce = 0; bounce < 50; bounce++)
	{
		HitRecord rec;
		if ((*world)->Hit(r, 0.001, DBL_MAX, rec))
		{
			Ray scattered;
			Color boundAtt;
			if (rec.MaterialPtr->Scatter(r, rec, boundAtt, scattered, localRandState))
			{
				attenuation = attenuation * boundAtt;
				r = scattered;
				continue;
			}

			// 흡수
			return Color(0.0, 0.0, 0.0);
		}

		// 더 이상 hit 하지 않으면 배경색에 감쇠를 적용하고 종료
		Vec3 unitDirection = UnitVector(r.Direction());
		double t = 0.5 * (unitDirection.Y() + 1.0);

		// 아래(흰색) -> 위(하늘색) 보간
		Color skyColor = (1.0 - t) * Color(1.0, 1.0, 1.0) + t * Color(0.5, 0.7, 1.0);

		return attenuation * skyColor;
	}

	// 최대 bounce 초과: 충분히 어두워졌다고 보고 종료
	return Color(0.0, 0.0, 0.0);
}

__global__ void render(Color* frameBuffer, int maxX, int maxY, int numSamples,
	Camera** camera,
	Hittable** world,
	curandState* randState)
{
	int i = threadIdx.x + blockIdx.x * blockDim.x;
	int j = threadIdx.y + blockIdx.y * blockDim.y;
	if (i >= maxX || j >= maxY) return;

	int pixelIndex = j * maxX  + i;
	curandState local = randState[pixelIndex];

	Color col(0.0, 0.0, 0.0);
	for (int s = 0; s < numSamples; ++s)
	{
		double u = (double(i) + double(curand_uniform(&local))) / double(maxX);
		double v = (double(j) + double(curand_uniform(&local))) / double(maxY);

		Ray r = (*camera)->GetRay(u, v);
		col += RayColor(r, world, &local);
	}

	randState[pixelIndex] = local;
	col = col / double(numSamples);
	col[0] = sqrt(col[0]);
	col[1] = sqrt(col[1]);
	col[2] = sqrt(col[2]);
	frameBuffer[pixelIndex] = col;
}

__global__ void createWorld(Hittable** list, Hittable** world, Camera** camera)
{
	// 단일 스레드에서 월드 구성
	if (threadIdx.x == 0 && blockIdx.x == 0) {
		// 바닥: 연한 노란색 Lambertian
		list[0] = new Sphere(
			Vector3(0.0, -100.5, -1.0), 100.0,
			new Lambertian(Color(0.8, 0.8, 0.0)));

		// 중앙: 난반사 구체
		list[1] = new Sphere(
			Vector3(0.0, 0.0, -1.0), 0.5,
			new Lambertian(Color(0.7, 0.3, 0.3)));

		// 왼쪽: 금속 구체 (흐릿한 반사)
		list[2] = new Sphere(
			Vector3(-1.0, 0.0, -1.0), 0.5,
			new Metal(Color(0.8, 0.8, 0.8), 0.3));

		// 오른쪽: 금속 구체 (선명한 반사)
		list[3] = new Sphere(
			Vector3(1.0, 0.0, -1.0), 0.5,
			new Metal(Color(0.8, 0.6, 0.2), 0.0));

		*world = new HittableList(list, 4);
		*camera = new Camera();
	}
}

__global__ void freeWorld(Hittable** list, Hittable** world, Camera** camera)
{
	if (threadIdx.x == 0 && blockIdx.x == 0) {
		for (int i = 0; i < 4; i++)
		{
			delete list[i];
		}
		delete* world;
		delete* camera;
	}
}

int main()
{
	checkCudaErrors(cudaDeviceSetLimit(cudaLimitStackSize, 8192)); // 8KB

	const int imageWidth = 1440;
	const int imageHeight = 720;

	const int blockWidth = 8;
	const int blockHeight = 8;

	dim3 threads(blockWidth, blockHeight);
	dim3 blocks(
		(imageWidth + blockWidth - 1) / blockWidth,
		(imageHeight + blockHeight - 1) / blockHeight
	);

	Color* frameBuffer = nullptr;
	size_t frameBufferSize = size_t(imageWidth) * size_t(imageHeight) * sizeof(Color);
	checkCudaErrors(cudaMallocManaged((void**)&frameBuffer, frameBufferSize));

	curandState* randState;
	checkCudaErrors(cudaMalloc((void**)&randState, imageWidth * imageHeight * sizeof(curandState)));

	Hittable** list;
	checkCudaErrors(cudaMalloc((void**)&list, 2 * sizeof(Hittable*)));
	Hittable** world;
	checkCudaErrors(cudaMalloc((void**)&world, sizeof(Hittable*)));
	Camera** camera;
	checkCudaErrors(cudaMalloc((void**)&camera, sizeof(Camera*)));

	createWorld<<<1, 1>>>(list, world, camera);
	checkCudaErrors(cudaGetLastError());
	checkCudaErrors(cudaDeviceSynchronize());

	renderInit<<<blocks, threads>>>(imageWidth, imageHeight, randState);
	checkCudaErrors(cudaGetLastError());
	checkCudaErrors(cudaDeviceSynchronize());

	render<<<blocks, threads>>>(frameBuffer, imageWidth, imageHeight, 30, camera, world, randState);
	checkCudaErrors(cudaGetLastError());
	checkCudaErrors(cudaDeviceSynchronize());

	std::ofstream outFile("output.ppm");
	outFile << "P3\n" << imageWidth << " " << imageHeight << "\n255\n";

	for (int j = imageHeight - 1; j >= 0; --j)
	{
		for (int i = 0; i < imageWidth; ++i)
		{
			size_t pixelIndex = size_t(j) * size_t(imageWidth) + size_t(i);
			Color col = frameBuffer[pixelIndex];
			int ir = int(255.99 * col.X());
			int ig = int(255.99 * col.Y());
			int ib = int(255.99 * col.Z());
			outFile << ir << " " << ig << " " << ib << "\n";
		}
	}

	freeWorld<<<1, 1>>>(list, world, camera);
	checkCudaErrors(cudaGetLastError());
	checkCudaErrors(cudaDeviceSynchronize());

	checkCudaErrors(cudaFree(randState));
	checkCudaErrors(cudaFree(list));
	checkCudaErrors(cudaFree(world));
	checkCudaErrors(cudaFree(camera));
	checkCudaErrors(cudaFree(frameBuffer));

    return 0;
}