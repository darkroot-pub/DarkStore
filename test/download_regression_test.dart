import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:darkroot/core/errors/app_exception.dart';
import 'package:darkroot/core/utils/image_url.dart';
import 'package:darkroot/data/models/app_model.dart';
import 'package:darkroot/data/repositories/download_repository.dart';

DioException _dio(DioExceptionType t, {int? status, Object? error}) => DioException(
      requestOptions: RequestOptions(path: '/x'),
      type: t,
      error: error,
      response: status == null
          ? null
          : Response(requestOptions: RequestOptions(path: '/x'), statusCode: status),
    );

void main() {
  group('download errors are readable (never raw exception text)', () {
    test('timeouts and stalls', () {
      for (final t in [
        DioExceptionType.connectionTimeout,
        DioExceptionType.receiveTimeout,
        DioExceptionType.sendTimeout,
      ]) {
        final m = DownloadRepository.friendlyError(_dio(t));
        expect(m.contains('DioException'), isFalse);
        expect(m.toLowerCase(), contains('try again'));
      }
    });

    test('no internet', () {
      expect(DownloadRepository.friendlyError(_dio(DioExceptionType.connectionError)),
          contains('No internet'));
      expect(
          DownloadRepository.friendlyError(
              _dio(DioExceptionType.unknown, error: const SocketException('x'))),
          contains('No internet'));
    });

    test('HTTP errors', () {
      expect(DownloadRepository.friendlyError(_dio(DioExceptionType.badResponse, status: 404)),
          contains('no longer available'));
      expect(DownloadRepository.friendlyError(_dio(DioExceptionType.badResponse, status: 403)),
          contains('refused'));
      expect(DownloadRepository.friendlyError(_dio(DioExceptionType.badResponse, status: 503)),
          contains('problem'));
    });

    test('our own exceptions keep their message', () {
      expect(DownloadRepository.friendlyError(const DownloadException('Custom text')),
          'Custom text');
    });

    test('disk full', () {
      expect(DownloadRepository.friendlyError(const FileSystemException('full')),
          contains('storage'));
    });
  });

  group('download state', () {
    test('a fresh repository has nothing running', () {
      final r = DownloadRepository();
      expect(r.isBusy('any'), isFalse);
      expect(r.getTask('any'), isNull);
    });

    test('the state flow contains every step', () {
      expect(DownloadStatus.values, containsAll([
        DownloadStatus.idle,
        DownloadStatus.downloading,
        DownloadStatus.verifying,
        DownloadStatus.completed, // ready to install
        DownloadStatus.installing,
        DownloadStatus.failed,
        DownloadStatus.cancelled,
      ]));
    });
  });

  group('size label (was "42.8 MB MB")', () {
    AppModel app(String size) => AppModel.fromMap('x', {'name': 'a', 'size': size});
    test('already has a unit', () => expect(app('42.8 MB').sizeLabel, '42.8 MB'));
    test('plain number gets MB', () => expect(app('777').sizeLabel, '777 MB'));
    test('empty stays empty', () => expect(app('').sizeLabel, ''));
  });

  group('image urls', () {
    test('empty and junk values do not crash', () {
      expect(normalizeImageUrl(''), '');
      expect(normalizeImageUrl('   '), '');
      expect(normalizeImageUrl('//cdn.example.com/a.png'), 'https://cdn.example.com/a.png');
    });
  });
}
